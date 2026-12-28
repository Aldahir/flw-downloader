import 'package:flutter/material.dart';
import '../models/media_models.dart';
import '../theme/app_tokens.dart';

/// Compact branded square icon for Facebook, Instagram, or TikTok.
class PlatformIconBox extends StatelessWidget {
  const PlatformIconBox({
    super.key,
    required this.platform,
    this.size = 24,
    this.borderRadius = 6,
  });

  final PlatformType platform;
  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: switch (platform) {
          PlatformType.facebook => AppColors.facebookBlue,
          PlatformType.instagram => null,
          PlatformType.tiktok => AppColors.tiktokDark,
          PlatformType.youtube => const Color(0xFFE62117),
          PlatformType.other => AppColors.accent,
        },
        gradient: platform == PlatformType.instagram
            ? const LinearGradient(
                begin: Alignment.bottomLeft,
                end: Alignment.topRight,
                colors: [
                  Color(0xFFFEDA75),
                  Color(0xFFFA7E1E),
                  Color(0xFFD62976),
                  Color(0xFF962FBF),
                ],
              )
            : null,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Center(
        child: switch (platform) {
          PlatformType.facebook => Text(
              'f',
              style: TextStyle(
                color: Colors.white,
                fontSize: size * 0.68,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
          PlatformType.instagram => Icon(
              Icons.camera_alt_outlined,
              color: Colors.white,
              size: size * 0.58,
            ),
          PlatformType.tiktok => Icon(
              Icons.music_note_rounded,
              color: Colors.white,
              size: size * 0.58,
            ),
          PlatformType.youtube => Icon(
              Icons.play_arrow_rounded,
              color: Colors.white,
              size: size * 0.7,
            ),
          PlatformType.other => Icon(
              Icons.public_rounded,
              color: Colors.white,
              size: size * 0.62,
            ),
        },
      ),
    );
  }
}

/// Compact horizontal platform chip used on Home ("Supported platforms").
class PlatformChip extends StatelessWidget {
  const PlatformChip({
    super.key,
    required this.platform,
    this.onTap,
  });

  final PlatformType platform;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: AppColors.borderOf(context)),
              boxShadow: AppShadows.card,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                PlatformIconBox(platform: platform, size: 19, borderRadius: 5),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    platform.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textOf(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tall selectable platform card used on Video Downloader screen.
class PlatformSelectorCard extends StatelessWidget {
  const PlatformSelectorCard({
    super.key,
    required this.platform,
    required this.selected,
    required this.onTap,
  });

  final PlatformType platform;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        label: platform.label,
        child: Material(
          color: selected ? AppColors.surfaceTintOf(context) : AppColors.surfaceOf(context),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                  color: selected ? AppColors.accent : AppColors.borderOf(context),
                  width: selected ? 1.5 : 1,
                ),
                boxShadow: selected ? null : AppShadows.card,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PlatformIconBox(
                    platform: platform,
                    size: 32,
                    borderRadius: 8,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    platform.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? AppColors.accentTextOf(context)
                          : AppColors.mutedOf(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
