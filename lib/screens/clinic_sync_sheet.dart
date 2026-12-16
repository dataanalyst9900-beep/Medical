import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';
import '../data/cloud_config.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';

/// Short status for the Settings row.
String clinicSyncStatus(AppStore store) {
  if (!CloudConfig.available) return 'Coming soon';
  if (!store.cloudConnected) return 'Not connected';
  if (store.pendingSync.isNotEmpty) return 'Sending ${store.pendingSync.length}…';
  final at = store.lastSyncAt;
  return at == null ? 'Connected' : 'Synced ${timeOf(at)}';
}

Future<void> showClinicSync(BuildContext context) =>
    showModalBottomSheet<void>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => const _ClinicSyncSheet());

class _ClinicSyncSheet extends StatefulWidget {
  const _ClinicSyncSheet();

  @override
  State<_ClinicSyncSheet> createState() => _ClinicSyncSheetState();
}

class _ClinicSyncSheetState extends State<_ClinicSyncSheet> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isNotEmpty) setState(() => _code.text = text);
  }

  Future<void> _connect() async {
    final store = StoreScope.read(context);
    if (_code.text.trim().isEmpty) {
      setState(() => _error = 'Please paste or type the clinic code');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await store.connectCloud?.call(_code.text) ?? ConnectResult.notAvailable;
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case ConnectResult.connected:
        Navigator.pop(context);
        showToast(context, 'Connected. Bills are now shared.', icon: Icons.cloud_done_rounded);
      case ConnectResult.wrongCode:
        setState(() => _error = "That code didn't work. Please check it and try again.");
      case ConnectResult.offline:
        setState(() => _error = "Couldn't reach the clinic storage. Check the internet and try again.");
      case ConnectResult.notAvailable:
        setState(() => _error = 'Clinic sync is not ready yet.');
    }
  }

  Future<void> _syncNow() async {
    final store = StoreScope.read(context);
    setState(() => _busy = true);
    final ok = await store.syncNow?.call() ?? false;
    if (!mounted) return;
    setState(() => _busy = false);
    showToast(context, ok ? 'All bills are up to date' : "Couldn't sync. It will try again by itself.");
  }

  Future<void> _disconnect() async {
    final store = StoreScope.read(context);
    final waiting = store.pendingSync.length;
    final ok = await confirmAction(
      context,
      title: 'Disconnect this phone?',
      message: waiting > 0
          ? '$waiting ${plural('change', waiting)} have not been sent yet and will stay only on this phone. Bills already here are kept.'
          : 'Bills already on this phone are kept. New bills will no longer be shared.',
      confirmLabel: 'Disconnect',
      icon: Icons.cloud_off_rounded,
    );
    if (!ok || !mounted) return;
    store.setCloudCode('');
    Navigator.pop(context);
    showToast(context, 'This phone is no longer connected');
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final connected = store.cloudConnected;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(AppSpace.page, 0, AppSpace.page, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconBubble(connected ? Icons.cloud_done_rounded : Icons.cloud_sync_rounded, size: 46),
                const SizedBox(width: 14),
                Expanded(child: Text(connected ? 'Connected to your clinic' : 'Clinic sync', style: AppText.title)),
              ],
            ),
            const SizedBox(height: 12),
            if (!CloudConfig.available)
              Text('Clinic sync is being set up. It turns on by itself with a coming app update.', style: AppText.secondary)
            else if (connected) ...[
              Text(
                'Bills and payment photos from every connected phone appear here, and bills made here appear on the others.',
                style: AppText.secondary,
              ),
              const SizedBox(height: 16),
              AppCard(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  children: [
                    _Fact(
                      'Last synced',
                      store.lastSyncAt == null ? 'Not yet' : '${friendlyDate(store.lastSyncAt!)}, ${timeOf(store.lastSyncAt!)}',
                    ),
                    _Fact(
                      'Waiting to send',
                      store.pendingSync.isEmpty ? 'Nothing' : '${store.pendingSync.length} ${plural('bill', store.pendingSync.length)}',
                    ),
                    _Fact('Bills on this phone', '${store.bills.length}'),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              PrimaryButton(label: _busy ? 'Syncing…' : 'Sync now', icon: Icons.sync_rounded, onPressed: _busy ? null : _syncNow),
              if (CloudConfig.builtInCode.isEmpty) ...[
                const SizedBox(height: 6),
                Center(
                  child: TextButton(
                    onPressed: _busy ? null : _disconnect,
                    style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                    child: const Text('Disconnect this phone'),
                  ),
                ),
              ],
            ] else ...[
              Text(
                'Connect every clinic phone with the same clinic code. They then share all bills and payment photos, so management sees new bills within a minute.',
                style: AppText.secondary,
              ),
              const SizedBox(height: 18),
              LabeledField(
                label: 'Clinic code',
                controller: _code,
                hint: 'Paste the clinic code',
                errorText: _error,
                textCapitalization: TextCapitalization.none,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _connect(),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(onPressed: _paste, icon: const Icon(Icons.content_paste_rounded), label: const Text('Paste')),
              ),
              const SizedBox(height: 8),
              PrimaryButton(label: _busy ? 'Connecting…' : 'Connect', icon: Icons.link_rounded, onPressed: _busy ? null : _connect),
            ],
          ],
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(child: Text(label, style: AppText.secondary)),
        Text(value, style: AppText.bodyStrong),
      ],
    ),
  );
}
