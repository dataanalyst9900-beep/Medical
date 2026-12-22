import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';
import '../theme/app_theme.dart';

/// A small strip at the top of Home when a new version is out. Nothing
/// happens until the person taps Update; then it shows the download and install.
class UpdateBadge extends StatelessWidget {
  const UpdateBadge({super.key, required this.info});
  final UpdateInfo info;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.read(context);
    final progress = info.progress;
    final (String title, String? action) = switch (info) {
      UpdateInfo(installing: true) => ('Installing… the app reopens in a moment', null),
      UpdateInfo(progress: final p?) => ('Downloading update · ${(p * 100).round()}%', null),
      UpdateInfo(needsPermission: true) => ('Allow installs for Al-Shamaim, then come back', 'Allow'),
      UpdateInfo(failed: true) => ('Update did not finish', 'Try again'),
      _ => ('New version ${info.version} available', 'Update'),
    };
    return Material(
      color: AppColors.tealSofter,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: action == null ? null : () => store.installUpdate?.call(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                children: [
                  if (info.busy)
                    const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.teal))
                  else
                    const Icon(Icons.system_update_rounded, size: 22, color: AppColors.tealDark),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: AppText.bodyStrong.copyWith(fontSize: 14.5, color: AppColors.tealDark),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (action != null)
                    Container(
                      margin: const EdgeInsets.only(left: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(color: AppColors.teal, borderRadius: BorderRadius.circular(999)),
                      child: Text(action, style: AppText.bodyStrong.copyWith(fontSize: 14, color: Colors.white)),
                    ),
                ],
              ),
            ),
            if (progress != null)
              LinearProgressIndicator(value: progress, minHeight: 3, color: AppColors.teal, backgroundColor: AppColors.tealSoft),
          ],
        ),
      ),
    );
  }
}
