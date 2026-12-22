import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../data/app_store.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/medicine_bits.dart';
import '../widgets/update_card.dart';
import 'backup_screen.dart';
import 'clinic_sync_sheet.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _editText(
    BuildContext context, {
    required String title,
    required String label,
    required String value,
    required String hint,
    required void Function(String) onSave,
    TextInputType? keyboard,
  }) async {
    final c = TextEditingController(text: value);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(AppSpace.page, 0, AppSpace.page, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppText.title),
            const SizedBox(height: 16),
            LabeledField(
              label: label,
              controller: c,
              hint: hint,
              autofocus: true,
              keyboardType: keyboard,
              onSubmitted: (_) => Navigator.pop(ctx, true),
            ),
            const SizedBox(height: 20),
            PrimaryButton(label: 'Save', icon: Icons.check_rounded, onPressed: () => Navigator.pop(ctx, true)),
          ],
        ),
      ),
    );
    if (saved == true) {
      onSave(c.text.trim());
      if (context.mounted) showToast(context, 'Saved');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = store.settings;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            ScreenHeader(title: 'Settings', leading: const BackCircleButton()),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppSpace.page, 6, AppSpace.page, 30),
                children: [
                  if (store.update != null) ...[UpdateBadge(info: store.update!), const SizedBox(height: 20)],
                  SectionLabel('CLINIC DETAILS · SHOWN ON BILLS'),
                  _Group(
                    children: [
                      _Row(
                        icon: Icons.local_hospital_rounded,
                        title: 'Clinic name',
                        value: s.clinicName.isEmpty ? 'Add name' : s.clinicName,
                        onTap: () => _editText(
                          context,
                          title: 'Clinic name',
                          label: 'Clinic name',
                          value: s.clinicName,
                          hint: 'Al-Shamaim Gynaemed Centre',
                          onSave: (v) => store.updateSettings((x) => x.clinicName = v),
                        ),
                      ),
                      _Row(
                        icon: Icons.call_rounded,
                        title: 'Phone number',
                        value: s.phone.isEmpty ? 'Add phone' : s.phone,
                        onTap: () => _editText(
                          context,
                          title: 'Phone number',
                          label: 'Phone number',
                          value: s.phone,
                          hint: 'e.g. 0300 1234567',
                          keyboard: TextInputType.phone,
                          onSave: (v) => store.updateSettings((x) => x.phone = v),
                        ),
                      ),
                      _Row(
                        icon: Icons.place_rounded,
                        title: 'Address',
                        value: s.address.isEmpty ? 'Add address' : s.address,
                        onTap: () => _editText(
                          context,
                          title: 'Address',
                          label: 'Address',
                          value: s.address,
                          hint: 'Street, city',
                          onSave: (v) => store.updateSettings((x) => x.address = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  SectionLabel('BILLS'),
                  _Group(
                    children: [
                      _Row(
                        icon: Icons.payments_rounded,
                        title: 'Money sign',
                        value: s.currency,
                        onTap: () => _editText(
                          context,
                          title: 'Money sign',
                          label: 'Shown before every price',
                          value: s.currency,
                          hint: 'Rs',
                          onSave: (v) => store.updateSettings((x) => x.currency = v.isEmpty ? 'Rs' : v),
                        ),
                      ),
                      _Row(icon: Icons.tag_rounded, title: 'Next bill number', value: '#${s.nextBillNumber}'),
                      _Row(
                        icon: Icons.help_outline_rounded,
                        title: 'How prices are worked out',
                        onTap: () => showModalBottomSheet(
                          context: context,
                          builder: (_) => Padding(
                            padding: const EdgeInsets.fromLTRB(AppSpace.page, 0, AppSpace.page, 28),
                            child: PricingExampleCard(currency: s.currency),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  SectionLabel('YOUR DATA'),
                  _Group(
                    children: [
                      _Row(
                        icon: Icons.cloud_sync_rounded,
                        title: 'Clinic sync',
                        value: clinicSyncStatus(store),
                        onTap: () => showClinicSync(context),
                      ),
                      if (store.cloudConnected)
                        _Row(
                          icon: Icons.notifications_active_rounded,
                          title: 'New bill alerts',
                          value: store.liveAlerts ? 'On' : 'Off',
                          onTap: () {
                            store.setLiveAlerts(!store.liveAlerts);
                            showToast(
                              context,
                              store.liveAlerts
                                  ? 'New bills from other phones will show as notifications'
                                  : 'New bill alerts are off on this phone',
                            );
                          },
                        ),
                      _Row(
                        icon: Icons.cloud_done_rounded,
                        title: 'Backup & Restore',
                        value: s.lastBackupAt == null ? 'Not backed up' : friendlyDate(s.lastBackupAt!),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BackupScreen())),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  SectionLabel('APP'),
                  _Group(
                    children: [
                      FutureBuilder<PackageInfo>(
                        future: PackageInfo.fromPlatform(),
                        builder: (_, snap) => _Row(
                          icon: Icons.system_update_rounded,
                          title: 'Updates',
                          value: store.update != null
                              ? '${store.update!.version} available'
                              : snap.hasData
                              ? 'Version ${snap.data!.version}'
                              : 'Check now',
                          onTap: () async {
                            final found = await store.checkForUpdate?.call() ?? false;
                            if (!context.mounted) return;
                            showToast(context, found ? 'A new version is ready. Tap Update at the top.' : 'You have the latest version');
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          children[i],
          if (i < children.length - 1) const Divider(height: 1, indent: 66, color: AppColors.line),
        ],
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, this.value, this.onTap});
  final IconData icon;
  final String title;
  final String? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(AppRadius.card),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        child: Row(
          children: [
            IconBubble(icon, size: 38),
            const SizedBox(width: 14),
            Expanded(child: Text(title, style: AppText.bodyStrong)),
            if (value != null)
              Flexible(
                child: Text(value!, style: AppText.secondary, textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            if (onTap != null) const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    ),
  );
}
