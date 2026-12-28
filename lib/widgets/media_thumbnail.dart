import 'package:flutter/material.dart';
import '../models/media_models.dart';
import '../theme/app_tokens.dart';

/// Rounded gradient square thumbnail for video or audio media items.
class MediaThumbnail extends StatelessWidget {
  const MediaThumbnail({
    super.key,
    required this.type,
    this.size = 46,
    this.borderRadius = AppRadius.md,
    this.showPlayOverlay = false,
  });

  final MediaType type;
  final double size;
  final double borderRadius;
  final bool showPlayOverlay;

  @override
  Widget build(BuildContext context) {
    final gradient = type.isAudio
        ? AppColors.audioGradient
        : AppColors.brandGradient;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Center(
        child: showPlayOverlay
            ? Container(
                width: size * 0.44,
                height: size * 0.44,
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: size * 0.28,
                  color: type.isAudio
                      ? AppColors.accentPink
                      : AppColors.accent,
                ),
              )
            : Icon(
                type.isAudio
                    ? Icons.music_note_rounded
                    : Icons.videocam_outlined,
                color: AppColors.onAccent,
                size: size * 0.46,
              ),
      ),
    );
  }
}
