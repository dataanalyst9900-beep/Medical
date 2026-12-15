import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../services/cloud_photos.dart';
import '../theme/app_theme.dart';

/// Shows a stored payment screenshot from a file (phone) or URL (web).
class ScreenshotImage extends StatelessWidget {
  const ScreenshotImage(this.path, {super.key, this.fit = BoxFit.cover, this.cloudKey});
  final String path;
  final BoxFit fit;

  /// Used when the phone's own copy is missing (for example after a restore on a new phone).
  final String? cloudKey;

  @override
  Widget build(BuildContext context) {
    Widget broken(BuildContext _, Object _, StackTrace? _) => Container(
          color: AppColors.bg,
          alignment: Alignment.center,
          child: const Icon(Icons.image_not_supported_outlined, color: AppColors.muted),
        );
    if (kIsWeb || path.startsWith('http') || path.startsWith('blob:') || path.startsWith('data:')) {
      return Image.network(path, fit: fit, errorBuilder: broken);
    }
    final cloud = cloudKey;
    if (cloud != null && CloudPhotos.enabled && !File(path).existsSync()) {
      return Image.network(CloudPhotos.urlFor(cloud), headers: CloudPhotos.authHeaders, fit: fit, errorBuilder: broken);
    }
    return Image.file(File(path), fit: fit, errorBuilder: broken);
  }
}

/// Full-screen, zoomable view of a payment screenshot.
class ScreenshotViewer extends StatelessWidget {
  const ScreenshotViewer({super.key, required this.path, required this.title, this.cloudKey});
  final String path;
  final String title;
  final String? cloudKey;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF0E1615),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0E1615),
          foregroundColor: Colors.white,
          title: Text(title, style: AppText.bodyStrong.copyWith(color: Colors.white)),
        ),
        body: InteractiveViewer(
          maxScale: 5,
          child: Center(child: ScreenshotImage(path, fit: BoxFit.contain, cloudKey: cloudKey)),
        ),
      );
}
