import 'package:flutter/material.dart';
import '../models/media_models.dart';
import '../theme/app_tokens.dart';
import 'media_thumbnail.dart';
import 'platform_badge.dart';

/// Reusable row card for Recent Downloads (Home) and Downloads library list.
class MediaItemCard extends StatelessWidget {
  const MediaItemCard({
    super.key,
    required this.item,
    required this.onTap,
    this.onLongPress,
    this.onConvert,
    this.showPlatformBadge = true,
    this.isLiked = false,
    this.isSaved = false,
  });

  final MediaItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onConvert;
  final bool showPlatformBadge;
  final bool isLiked;
  final bool isSaved;

  @override
  Widget build(BuildContext context) {
    final isAudio = item.type.isAudio;
    final surface = AppColors.surfaceOf(context);
    final border = AppColors.borderOf(context);
    final textColor = AppColors.textOf(context);
    final mutedColor = AppColors.mutedOf(context);
    final isDark = AppColors.isDark(context);

    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: border),
            boxShadow: isDark ? null : AppShadows.card,
          ),
          child: Row(
            children: [
              MediaThumbnail(type: item.type, size: 46, borderRadius: 12),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: textColor,
                            ),
                          ),
                        ),
                        if (isLiked)
                          const Padding(
                            padding: EdgeInsets.only(left: 4),
                            child: Icon(
                              Icons.favorite_rounded,
                              size: 14,
                              color: AppColors.accentPink,
                            ),
                          ),
                        if (isSaved)
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Icon(
                              Icons.bookmark_rounded,
                              size: 14,
                              color: AppColors.accentTextOf(context),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (showPlatformBadge) ...[
                          PlatformIconBox(
                            platform: item.platform,
                            size: 14,
                            borderRadius: 4,
                          ),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(
                            showPlatformBadge
                                ? item.summaryMeta
                                : '${item.qualityLabel} · ${item.formattedSize} · ${item.platform.label}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: mutedColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              if (onConvert != null && !isAudio)
                IconButton(
                  tooltip: 'Converter para MP3',
                  visualDensity: VisualDensity.compact,
                  onPressed: onConvert,
                  icon: Icon(
                    Icons.music_note_rounded,
                    size: 20,
                    color: AppColors.accentTextOf(context),
                  ),
                ),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: isAudio
                      ? AppColors.surfaceMutedOf(context)
                      : AppColors.surfaceTintOf(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: 20,
                  color: AppColors.accentTextOf(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
