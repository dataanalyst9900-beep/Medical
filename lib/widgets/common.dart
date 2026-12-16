import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../brand.dart';
import '../theme/app_theme.dart';

/// A white rounded card with a hairline border and a very soft shadow.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.onTap, this.color, this.borderColor});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.card);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? AppColors.surface,
        borderRadius: radius,
        border: Border.all(color: borderColor ?? AppColors.line),
        boxShadow: softShadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Round soft-tinted circle holding an icon.
class IconBubble extends StatelessWidget {
  const IconBubble(this.icon, {super.key, this.size = 44, this.color = AppColors.teal, this.background = AppColors.tealSoft});
  final IconData icon;
  final double size;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: background, shape: BoxShape.circle),
    child: Icon(icon, color: color, size: size * 0.52),
  );
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, this.onPressed, this.icon, this.height = 58, this.expand = true, this.color});
  final String label;

  /// Background colour; teal when not given.
  final Color? color;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;
  final bool expand;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // On narrow phones the words matter more than the icon, so the icon goes.
      final showIcon = icon != null && (!box.hasBoundedWidth || box.maxWidth >= 180);
      final button = FilledButton(
        onPressed: onPressed == null
            ? null
            : () {
                HapticFeedback.lightImpact();
                onPressed!();
              },
        style: FilledButton.styleFrom(
          minimumSize: Size(64, height),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          backgroundColor: color,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showIcon) ...[Icon(icon, size: 24), const SizedBox(width: 10)],
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis, maxLines: 1)),
          ],
        ),
      );
      return expand ? SizedBox(width: double.infinity, child: button) : button;
    },
  );
}

/// Soft teal button for second-choice actions.
class SoftButton extends StatelessWidget {
  const SoftButton({super.key, required this.label, this.onPressed, this.icon, this.danger = false, this.expand = true, this.height = 54});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool danger;
  final bool expand;
  final double height;

  @override
  Widget build(BuildContext context) {
    final fg = danger ? AppColors.danger : AppColors.tealDark;
    final bg = danger ? AppColors.dangerSoft : AppColors.tealSoft;
    final button = FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        minimumSize: Size(64, height),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        textStyle: const TextStyle(fontFamily: 'Figtree', fontSize: 16, fontWeight: FontWeight.w700),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 22), const SizedBox(width: 8)],
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// A big round + or − button.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.size = 56,
    this.tooltip,
    this.filled = false,
    this.color,
    this.softColor,
    this.iconColor,
  });
  final IconData icon;
  final Color? color;
  final Color? softColor;
  final Color? iconColor;
  final VoidCallback? onPressed;
  final double size;
  final String? tooltip;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      label: tooltip,
      child: Material(
        color: filled ? (color ?? AppColors.teal) : (softColor ?? AppColors.tealSoft),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled
              ? () {
                  HapticFeedback.selectionClick();
                  onPressed!();
                }
              : null,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              icon,
              size: size * 0.48,
              color: !enabled ? AppColors.lineStrong : (filled ? Colors.white : (iconColor ?? AppColors.tealDark)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small label above a group of things.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, right: 0, bottom: 8),
    child: Row(
      children: [
        Expanded(child: Text(text, style: AppText.label)),
        ?trailing,
      ],
    ),
  );
}

/// A field with its label written above it, never hidden inside.
class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.helper,
    this.errorText,
    this.keyboardType,
    this.prefixText,
    this.autofocus = false,
    this.onChanged,
    this.textInputAction,
    this.onSubmitted,
    this.focusNode,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.sentences,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final String? helper;
  final String? errorText;
  final TextInputType? keyboardType;
  final String? prefixText;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization textCapitalization;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(label, style: AppText.label.copyWith(color: AppColors.ink)),
      ),
      TextField(
        controller: controller,
        focusNode: focusNode,
        autofocus: autofocus,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        onSubmitted: onSubmitted,
        onChanged: onChanged,
        inputFormatters: inputFormatters,
        textCapitalization: textCapitalization,
        style: AppText.body.copyWith(fontSize: 17, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: hint,
          errorText: errorText,
          prefixText: prefixText == null ? null : '$prefixText  ',
          prefixStyle: AppText.body.copyWith(fontSize: 17, color: AppColors.muted, fontWeight: FontWeight.w600),
        ),
      ),
      if (helper != null && errorText == null)
        Padding(
          padding: const EdgeInsets.only(left: 4, top: 8),
          child: Text(helper!, style: AppText.secondary),
        ),
    ],
  );
}

final moneyInput = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];
final wholeNumberInput = [FilteringTextInputFormatter.digitsOnly];

/// Friendly empty screen: an icon, a title, a sentence and one action.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action});
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconBubble(icon, size: 72),
        const SizedBox(height: 16),
        Text(title, style: AppText.section.copyWith(fontSize: 19), textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(message, style: AppText.secondary.copyWith(fontSize: 15.5), textAlign: TextAlign.center),
        if (action != null) ...[const SizedBox(height: 20), action!],
      ],
    ),
  );
}

/// Shows a short message at the bottom. Pass [onUndo] to offer Undo.
/// [lift] raises it so it never covers buttons pinned to the bottom of a screen.
void showToast(BuildContext context, String message, {VoidCallback? onUndo, IconData icon = Icons.check_circle_rounded, double lift = 0}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: Duration(milliseconds: onUndo != null ? 4000 : 2200),
      // Messages with Undo would otherwise stay until tapped.
      persist: false,
      showCloseIcon: false,
      margin: EdgeInsets.fromLTRB(16, 0, 16, 12 + lift),
      content: Row(
        children: [
          Icon(icon, color: const Color(0xFF7FE0CF), size: 22),
          const SizedBox(width: 12),
          Expanded(child: Text(message)),
        ],
      ),
      action: onUndo == null ? null : SnackBarAction(label: 'Undo', onPressed: onUndo),
    ),
  );
}

/// Asks before something that can't be taken back easily.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = true,
  IconData icon = Icons.delete_outline_rounded,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconBubble(
              icon,
              size: 56,
              color: destructive ? AppColors.danger : AppColors.teal,
              background: destructive ? AppColors.dangerSoft : AppColors.tealSoft,
            ),
            const SizedBox(height: 14),
            Text(title, style: AppText.section.copyWith(fontSize: 20), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(message, style: AppText.secondary.copyWith(fontSize: 15.5), textAlign: TextAlign.center),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: SoftButton(label: 'Cancel', onPressed: () => Navigator.pop(ctx, false)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(64, 54),
                      backgroundColor: destructive ? AppColors.danger : AppColors.teal,
                      textStyle: const TextStyle(fontFamily: 'Figtree', fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    child: Text(confirmLabel),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return result ?? false;
}

/// The clinic's mark: the caring hands and cross from the clinic logo.
class ClinicMark extends StatelessWidget {
  const ClinicMark({super.key, this.size = 36});
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(Brand.logoMark, width: size, height: size, filterQuality: FilterQuality.medium);
}

/// A simple screen header: big title, optional subtitle and trailing action.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.title, this.subtitle, this.trailing, this.leading});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(AppSpace.page, 14, AppSpace.page - 4, 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: 8)],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppText.hero.copyWith(fontSize: 28)),
              if (subtitle != null) ...[const SizedBox(height: 2), Text(subtitle!, style: AppText.secondary)],
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Round back button used on pushed screens.
class BackCircleButton extends StatelessWidget {
  const BackCircleButton({super.key, this.icon = Icons.arrow_back_rounded, this.label = 'Back', this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onPressed ?? () => Navigator.maybePop(context),
    style: IconButton.styleFrom(
      backgroundColor: AppColors.surface,
      side: const BorderSide(color: AppColors.line),
      minimumSize: const Size(48, 48),
    ),
    icon: Icon(icon, color: AppColors.ink),
  );
}

/// Choice pill used for small sets of options.
class ChoicePill extends StatelessWidget {
  const ChoicePill({super.key, required this.label, required this.selected, required this.onTap, this.icon});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 180),
    decoration: BoxDecoration(
      color: selected ? AppColors.teal : AppColors.surface,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: selected ? AppColors.teal : AppColors.lineStrong),
    ),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, size: 18, color: selected ? Colors.white : AppColors.muted), const SizedBox(width: 6)],
                Text(label, style: AppText.bodyStrong.copyWith(fontSize: 15, color: selected ? Colors.white : AppColors.ink)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
