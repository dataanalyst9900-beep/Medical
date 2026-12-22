// Shared storage for the Al-Shamaim billing app, so every phone sees the same
// bills and payment screenshots.
//
//   GET  /api/ping               check the clinic code
//   POST /api/bills              save bills: {"bills":[{"id","number","deleted","data"}]}
//   GET  /api/bills?since=<seq>  bills changed after <seq>, oldest change first
//   PUT  /photos/<name>          save a payment screenshot (JPEG, PNG or WebP, up to 8 MB)
//   GET  /photos/<name>          read it back
//   POST /api/medicines          save medicines: {"medicines":[{"id","deleted","data"}]}
//   GET  /api/medicines?since=<seq>  medicines changed after <seq>
//   GET  /api/live               WebSocket: told the moment another phone saves a new bill
//
// Every request needs "Authorization: Bearer <clinic code>". The code is typed
// into each phone once; it is not inside the app download.

const MAX_PHOTO = 8 * 1024 * 1024;
const MAX_BILL = 256 * 1024;
const TYPES = new Set(['image/jpeg', 'image/png', 'image/webp']);
const NAME = /^[A-Za-z0-9._-]{1,200}$/;
const ID = /^[A-Za-z0-9._-]{1,80}$/;
const PAGE = 500;

function same(a, b) {
  // Constant-time comparison of two strings.
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

let ready = false;
async function setup(db) {
  if (ready) return;
  await db.batch([
    db.prepare(`CREATE TABLE IF NOT EXISTS bills (
      id TEXT PRIMARY KEY,
      number INTEGER NOT NULL,
      seq INTEGER NOT NULL,
      deleted INTEGER NOT NULL DEFAULT 0,
      data TEXT,
      updated_at TEXT NOT NULL
    )`),
    db.prepare('CREATE INDEX IF NOT EXISTS bills_seq ON bills(seq)'),
    db.prepare('CREATE INDEX IF NOT EXISTS bills_number ON bills(number)'),
    db.prepare(`CREATE TABLE IF NOT EXISTS medicines (
      id TEXT PRIMARY KEY,
      seq INTEGER NOT NULL,
      deleted INTEGER NOT NULL DEFAULT 0,
      data TEXT,
      updated_at TEXT NOT NULL
    )`),
    db.prepare('CREATE INDEX IF NOT EXISTS medicines_seq ON medicines(seq)'),
  ]);
  ready = true;
}

async function saveBills(request, env, ctx) {
  const body = await request.json().catch(() => null);
  if (!body || !Array.isArray(body.bills) || body.bills.length > 200) {
    return new Response('Bad request', { status: 400 });
  }
  const db = env.DB;
  const renumbered = {};
  const fresh = []; // bills this request created, for the live alerts
  for (const b of body.bills) {
    if (!b || typeof b.id !== 'string' || !ID.test(b.id)) continue;
    const deleted = b.deleted ? 1 : 0;
    const data = deleted ? null : typeof b.data === 'string' ? b.data : JSON.stringify(b.data ?? null);
    if (data && data.length > MAX_BILL) continue;
    let number = Number.isInteger(b.number) ? b.number : 0;

    // Two phones can make the same bill number while offline. The first one
    // keeps it; the later bill gets the next free number.
    if (!deleted && number > 0) {
      const clash = await db.prepare('SELECT id FROM bills WHERE number = ? AND id != ? AND deleted = 0 LIMIT 1').bind(number, b.id).first();
      if (clash) {
        const top = await db.prepare('SELECT COALESCE(MAX(number), 0) AS n FROM bills').first();
        number = Math.max(top.n, number) + 1;
        renumbered[b.id] = number;
      }
    }
    if (!deleted) {
      const had = await db.prepare('SELECT 1 AS x FROM bills WHERE id = ?').bind(b.id).first();
      if (!had) {
        const a = b.alert && typeof b.alert === 'object' ? b.alert : {};
        fresh.push({
          id: b.id,
          number: renumbered[b.id] ?? number,
          total: Number(a.total) || 0,
          patient: typeof a.patient === 'string' ? a.patient.slice(0, 80) : '',
          items: Number.isInteger(a.items) ? a.items : 0,
        });
      }
    }
    let stored = data;
    if (stored && renumbered[b.id]) {
      const parsed = JSON.parse(stored);
      parsed.number = number;
      stored = JSON.stringify(parsed);
    }
    await db
      .prepare(
        `INSERT INTO bills (id, number, seq, deleted, data, updated_at)
         VALUES (?1, ?2, (SELECT COALESCE(MAX(seq), 0) + 1 FROM bills), ?3, ?4, ?5)
         ON CONFLICT(id) DO UPDATE SET
           number = CASE WHEN ?3 = 1 THEN bills.number ELSE ?2 END,
           seq = (SELECT COALESCE(MAX(seq), 0) + 1 FROM bills),
           deleted = ?3,
           data = CASE WHEN ?3 = 1 THEN bills.data ELSE ?4 END,
           updated_at = ?5`,
      )
      .bind(b.id, number, deleted, stored, new Date().toISOString())
      .run();
  }
  if (fresh.length) {
    tell(env, ctx, { type: 'bills', from: (request.headers.get('X-Device') || '').slice(0, 64), bills: fresh });
  }
  return Response.json({ ok: true, renumbered });
}

// One room for the clinic. Phones keep a WebSocket open here; when a bill is
// saved, every phone hears about it at once. Hibernation keeps idle sockets free.
export class ClinicRoom {
  constructor(state) {
    this.state = state;
    // Keep-alive pings are answered without waking the room.
    this.state.setWebSocketAutoResponse(new WebSocketRequestResponsePair('ping', 'pong'));
  }

  async fetch(request) {
    const url = new URL(request.url);
    if (url.pathname === '/notify') {
      const msg = await request.text();
      for (const ws of this.state.getWebSockets()) {
        try {
          ws.send(msg);
        } catch {}
      }
      return new Response('ok');
    }
    if (request.headers.get('Upgrade') !== 'websocket') return new Response('Expected a WebSocket', { status: 426 });
    const pair = new WebSocketPair();
    this.state.acceptWebSocket(pair[1]);
    return new Response(null, { status: 101, webSocket: pair[0] });
  }

  webSocketMessage() {}

  webSocketClose(ws, code) {
    try {
      ws.close(code === 1005 ? 1000 : code, 'bye');
    } catch {}
  }

  webSocketError() {}
}

function tell(env, ctx, message) {
  const room = env.LIVE.get(env.LIVE.idFromName('clinic'));
  // Tell the other phones; never let this slow down or fail the save.
  ctx.waitUntil(room.fetch('https://live/notify', { method: 'POST', body: JSON.stringify(message) }).catch(() => {}));
}

// The clinic's medicine list, shared by every phone. The last change wins.
async function saveMedicines(request, env, ctx) {
  const body = await request.json().catch(() => null);
  if (!body || !Array.isArray(body.medicines) || body.medicines.length > 500) {
    return new Response('Bad request', { status: 400 });
  }
  const db = env.DB;
  let saved = 0;
  for (const m of body.medicines) {
    if (!m || typeof m.id !== 'string' || !ID.test(m.id)) continue;
    const deleted = m.deleted ? 1 : 0;
    const data = deleted ? null : typeof m.data === 'string' ? m.data : JSON.stringify(m.data ?? null);
    if (data && data.length > 16 * 1024) continue;
    await db
      .prepare(
        `INSERT INTO medicines (id, seq, deleted, data, updated_at)
         VALUES (?1, (SELECT COALESCE(MAX(seq), 0) + 1 FROM medicines), ?2, ?3, ?4)
         ON CONFLICT(id) DO UPDATE SET
           seq = (SELECT COALESCE(MAX(seq), 0) + 1 FROM medicines),
           deleted = ?2,
           data = CASE WHEN ?2 = 1 THEN medicines.data ELSE ?3 END,
           updated_at = ?4`,
      )
      .bind(m.id, deleted, data, new Date().toISOString())
      .run();
    saved++;
  }
  if (saved) tell(env, ctx, { type: 'medicines', from: (request.headers.get('X-Device') || '').slice(0, 64) });
  return Response.json({ ok: true });
}

async function listMedicines(url, env) {
  const since = Math.max(0, Number(url.searchParams.get('since')) || 0);
  const { results } = await env.DB.prepare('SELECT id, seq, deleted, data FROM medicines WHERE seq > ? ORDER BY seq LIMIT ?')
    .bind(since, PAGE)
    .all();
  const medicines = results.map((r) => ({
    id: r.id,
    seq: r.seq,
    deleted: r.deleted === 1,
    data: r.deleted === 1 || !r.data ? null : JSON.parse(r.data),
  }));
  const cursor = medicines.length ? medicines[medicines.length - 1].seq : since;
  return Response.json({ medicines, cursor, more: medicines.length === PAGE });
}

async function listBills(url, env) {
  const since = Math.max(0, Number(url.searchParams.get('since')) || 0);
  const { results } = await env.DB.prepare('SELECT id, number, seq, deleted, data FROM bills WHERE seq > ? ORDER BY seq LIMIT ?')
    .bind(since, PAGE)
    .all();
  const bills = results.map((r) => ({
    id: r.id,
    number: r.number,
    seq: r.seq,
    deleted: r.deleted === 1,
    data: r.deleted === 1 || !r.data ? null : JSON.parse(r.data),
  }));
  const cursor = bills.length ? bills[bills.length - 1].seq : since;
  return Response.json({ bills, cursor, more: bills.length === PAGE });
}

async function photos(request, env, key) {
  if (request.method === 'PUT') {
    const type = (request.headers.get('Content-Type') || '').split(';')[0].trim();
    if (!TYPES.has(type)) return new Response('Only images are accepted', { status: 415 });
    const length = Number(request.headers.get('Content-Length') || 0);
    if (length > MAX_PHOTO) return new Response('Image too large', { status: 413 });
    const body = await request.arrayBuffer();
    if (body.byteLength === 0 || body.byteLength > MAX_PHOTO) return new Response('Bad image size', { status: 413 });
    await env.PHOTOS.put(key, body, { httpMetadata: { contentType: type } });
    return Response.json({ key });
  }
  if (request.method === 'GET') {
    const obj = await env.PHOTOS.get(key);
    if (!obj) return new Response('Not found', { status: 404 });
    return new Response(obj.body, {
      headers: {
        'Content-Type': obj.httpMetadata?.contentType || 'image/jpeg',
        'Cache-Control': 'private, max-age=31536000, immutable',
      },
    });
  }
  return new Response('Method not allowed', { status: 405 });
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    const auth = request.headers.get('Authorization') || '';
    if (!env.CLINIC_CODE || !same(auth, `Bearer ${env.CLINIC_CODE}`)) {
      return new Response('Unauthorized', { status: 401 });
    }

    const photo = url.pathname.match(/^\/photos\/(.+)$/);
    if (photo) {
      if (!NAME.test(photo[1])) return new Response('Not found', { status: 404 });
      return photos(request, env, photo[1]);
    }

    if (url.pathname === '/api/ping') return Response.json({ ok: true, live: true });

    if (url.pathname === '/api/live') {
      return env.LIVE.get(env.LIVE.idFromName('clinic')).fetch(request);
    }

    if (url.pathname === '/api/medicines') {
      await setup(env.DB);
      if (request.method === 'POST') return saveMedicines(request, env, ctx);
      if (request.method === 'GET') return listMedicines(url, env);
      return new Response('Method not allowed', { status: 405 });
    }

    if (url.pathname === '/api/bills') {
      await setup(env.DB);
      if (request.method === 'POST') return saveBills(request, env, ctx);
      if (request.method === 'GET') return listBills(url, env);
      return new Response('Method not allowed', { status: 405 });
    }
    return new Response('Not found', { status: 404 });
  },
};
