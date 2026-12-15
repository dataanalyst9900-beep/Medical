import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/app_store.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Gentle card telling the clinic that a newer version is ready.
class UpdateCard extends StatelessWidget {
  const UpdateCard({super.key, required this.info, this.onLater});
  final UpdateInfo info;
  final VoidCallback? onLater;

  @override
  Widget build(BuildContext context) => AppCard(
        color: AppColors.tealSofter,
        borderColor: AppColors.tealSoft,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const IconBubble(Icons.system_update_rounded, size: 44, background: Colors.white),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('A new version is ready', style: AppText.bodyStrong.copyWith(color: AppColors.tealDark)),
                Text('Version ${info.version}', style: AppText.secondary.copyWith(fontSize: 14)),
              ]),
            ),
          ]),
          if (info.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(info.notes, style: AppText.body.copyWith(fontSize: 15)),
          ],
          const SizedBox(height: 14),
          Row(children: [
            if (onLater != null) ...[
              Expanded(child: SoftButton(label: 'Later', onPressed: onLater, height: 50)),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: PrimaryButton(
                label: 'Update now',
                height: 50,
                onPressed: () async {
                  final ok = await launchUrl(Uri.parse(info.url), mode: LaunchMode.externalApplication);
                  if (!ok && context.mounted) showToast(context, "Couldn't open the update. Please try again later.", icon: Icons.info_outline_rounded);
                },
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Text('Your bills and medicines stay safe when you update.', style: AppText.secondary.copyWith(fontSize: 13.5)),
        ]),
      );
}
