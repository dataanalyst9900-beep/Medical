import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';
import '../services/backup_service.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool _working = false;

  Future<void> _backUp() async {
    final store = StoreScope.read(context);
    setState(() => _working = true);
    try {
      await BackupService.backUp(store);
      if (mounted && store.settings.lastBackupAt != null) showToast(context, 'Backup ready. Keep the file somewhere safe.');
    } catch (_) {
      if (mounted) showToast(context, "Couldn't make the backup. Please try again.", icon: Icons.info_outline_rounded);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _restore() async {
    final store = StoreScope.read(context);
    Map<String, dynamic>? data;
    try {
      data = await BackupService.pickBackup();
    } on FormatException catch (e) {
      if (mounted) showToast(context, e.message, icon: Icons.info_outline_rounded);
      return;
    } catch (_) {
      if (mounted) showToast(context, "Couldn't open that file. Please try again.", icon: Icons.info_outline_rounded);
      return;
    }
    if (data == null || !mounted) return;
    final bills = (data['bills'] as List?)?.length ?? 0;
    final meds = (data['medicines'] as List?)?.length ?? 0;
    final ok = await confirmAction(
      context,
      title: 'Restore this backup?',
      message:
          'It has $bills ${plural('bill', bills)} and $meds ${plural('medicine', meds)}. '
          'It will replace what is on this phone now.',
      confirmLabel: 'Restore',
      icon: Icons.settings_backup_restore_rounded,
    );
    if (!ok || !mounted) return;
    setState(() => _working = true);
    try {
      await BackupService.restore(store, data);
      if (mounted) showToast(context, 'Your data has been restored');
    } catch (_) {
      if (mounted) showToast(context, "This backup couldn't be restored. Nothing was changed.", icon: Icons.info_outline_rounded);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final last = store.settings.lastBackupAt;
    final safe = last != null && DateTime.now().difference(last).inDays < 7;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            ScreenHeader(title: 'Backup & Restore', leading: const BackCircleButton()),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppSpace.page, 6, AppSpace.page, 30),
                children: [
                  AppCard(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      children: [
                        IconBubble(
                          safe ? Icons.cloud_done_rounded : Icons.cloud_upload_rounded,
                          size: 72,
                          color: safe ? AppColors.teal : AppColors.amber,
                          background: safe ? AppColors.tealSoft : AppColors.amberSoft,
                        ),
                        const SizedBox(height: 14),
                        Text(safe ? 'Your data is backed up' : 'Make a backup', style: AppText.title, textAlign: TextAlign.center),
                        const SizedBox(height: 6),
                        Text(
                          last == null ? 'No backup yet. It only takes a moment.' : 'Last backup: ${friendlyDate(last)}, ${timeOf(last)}',
                          style: AppText.secondary,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${store.bills.length} ${plural('bill', store.bills.length)} · ${store.medicines.length} ${plural('medicine', store.medicines.length)}',
                          style: AppText.secondary,
                        ),
                        const SizedBox(height: 20),
                        PrimaryButton(
                          label: _working ? 'Please wait…' : 'Back up now',
                          icon: Icons.cloud_upload_rounded,
                          onPressed: _working ? null : _backUp,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  AppCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const IconBubble(Icons.lightbulb_outline_rounded, size: 40),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Back up saves one file with all your bills, medicines and payment screenshots. '
                            'Send it to Google Drive, WhatsApp or email so it is safe even if this phone is lost.',
                            style: AppText.body.copyWith(fontSize: 15),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  AppCard(
                    padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: store.settings.backupReminder,
                      activeThumbColor: Colors.white,
                      activeTrackColor: AppColors.teal,
                      onChanged: (v) => store.updateSettings((s) => s.backupReminder = v),
                      title: Text('Remind me every week', style: AppText.bodyStrong),
                      subtitle: Text('A small note on the Overview', style: AppText.secondary.copyWith(fontSize: 14)),
                    ),
                  ),
                  const SizedBox(height: 26),
                  SectionLabel('MOVING TO A NEW PHONE?'),
                  SoftButton(
                    label: 'Restore from a backup file',
                    icon: Icons.settings_backup_restore_rounded,
                    onPressed: _working ? null : _restore,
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
