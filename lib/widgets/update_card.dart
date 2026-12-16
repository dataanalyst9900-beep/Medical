import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Shown only when Android needs the person once to finish an update.
class UpdateCard extends StatelessWidget {
  const UpdateCard({super.key, required this.info, this.onLater});
  final UpdateInfo info;
  final VoidCallback? onLater;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.read(context);
    final permission = info.needsPermission;
    return AppCard(
      color: AppColors.tealSofter,
      borderColor: AppColors.tealSoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconBubble(Icons.system_update_rounded, size: 44, background: Colors.white),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      permission ? 'Allow automatic updates' : 'A new version is ready',
                      style: AppText.bodyStrong.copyWith(color: AppColors.tealDark),
                    ),
                    Text('Version ${info.version}', style: AppText.secondary.copyWith(fontSize: 14)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            permission
                ? 'One time only: turn on "Allow from this source" so the app can keep itself up to date.'
                : info.notes.trim().isNotEmpty
                ? info.notes
                : 'Tap Update now. After this, updates will install by themselves.',
            style: AppText.body.copyWith(fontSize: 15),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              if (onLater != null) ...[
                Expanded(
                  child: SoftButton(label: 'Later', onPressed: onLater, height: 50),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: PrimaryButton(label: permission ? 'Allow' : 'Update now', height: 50, onPressed: () => store.installUpdate?.call()),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Your bills and medicines stay safe when you update.', style: AppText.secondary.copyWith(fontSize: 13.5)),
        ],
      ),
    );
  }
}
