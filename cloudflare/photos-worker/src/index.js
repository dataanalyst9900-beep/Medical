// Stores and serves payment screenshots for the Al-Shamaim billing app.
//
//   PUT /photos/<name>   save an image (JPEG, PNG or WebP, up to 8 MB)
//   GET /photos/<name>   read it back
//
// Every request needs "Authorization: Bearer <UPLOAD_KEY>". There is no way
// to list or delete photos through this service.

const MAX_BYTES = 8 * 1024 * 1024;
const TYPES = new Set(['image/jpeg', 'image/png', 'image/webp']);
const NAME = /^[A-Za-z0-9._-]{1,200}$/;

function same(a, b) {
  // Constant-time comparison of two strings.
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const match = url.pathname.match(/^\/photos\/(.+)$/);
    if (!match || !NAME.test(match[1])) return new Response('Not found', { status: 404 });
    const key = match[1];

    const auth = request.headers.get('Authorization') || '';
    if (!env.UPLOAD_KEY || !same(auth, `Bearer ${env.UPLOAD_KEY}`)) {
      return new Response('Unauthorized', { status: 401 });
    }

    if (request.method === 'PUT') {
      const type = (request.headers.get('Content-Type') || '').split(';')[0].trim();
      if (!TYPES.has(type)) return new Response('Only images are accepted', { status: 415 });
      const length = Number(request.headers.get('Content-Length') || 0);
      if (length > MAX_BYTES) return new Response('Image too large', { status: 413 });
      const body = await request.arrayBuffer();
      if (body.byteLength === 0 || body.byteLength > MAX_BYTES) return new Response('Bad image size', { status: 413 });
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
  },
};
