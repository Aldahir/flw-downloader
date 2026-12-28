import 'package:flutter/material.dart';
import '../theme/app_tokens.dart';

/// Outlined circular icon button used across top bars (back, help, search).
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.size = 38,
    this.iconSize = 18,
    this.iconColor,
    this.backgroundColor,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final double size;
  final double iconSize;
  final Color? iconColor;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: backgroundColor ?? AppColors.surfaceOf(context),
      shape: CircleBorder(
        side: BorderSide(color: AppColors.borderOf(context), width: 1),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(
            icon,
            size: iconSize,
            color: iconColor ?? AppColors.textOf(context),
          ),
        ),
      ),
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

/// Centered top bar with circular back button and optional help button.
class VidSnapAppBar extends StatelessWidget {
  const VidSnapAppBar({
    super.key,
    required this.title,
    this.onBack,
    this.onHelp,
    this.trailing,
  });

  final String title;
  final VoidCallback? onBack;
  final VoidCallback? onHelp;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Row(
        children: [
          CircleIconButton(
            icon: Icons.chevron_left_rounded,
            iconSize: 22,
            tooltip: 'Voltar',
            onTap: onBack ?? () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
          trailing ??
              (onHelp == null
                  ? const SizedBox(width: 38)
                  : CircleIconButton(
                icon: Icons.help_outline_rounded,
                iconSize: 19,
                tooltip: 'Ajuda',
                onTap: onHelp!,
              )),
        ],
      ),
    );
  }
}

/// Reusable section title with optional action label ("See all") on left or right.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.actionOnLeft = false,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool actionOnLeft;

  @override
  Widget build(BuildContext context) {
    final actionWidget = (actionLabel != null && onAction != null)
        ? InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: 2,
              ),
              child: Text(
                actionLabel!,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.accentTextOf(context),
                ),
              ),
            ),
          )
        : null;

    final titleWidget = Text(
      title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
    );

    if (actionOnLeft && actionWidget != null) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Expanded(child: titleWidget),
          const SizedBox(width: AppSpacing.sm),
          actionWidget,
        ],
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        ?actionWidget,
        titleWidget,
      ],
    );
  }
}
