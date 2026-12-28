import 'package:flutter/material.dart';
import '../models/media_models.dart';
import '../theme/app_tokens.dart';
import 'media_thumbnail.dart';
import 'platform_badge.dart';

/// Card representing an active, paused, queued, or completed download task.
class DownloadProgressCard extends StatelessWidget {
  const DownloadProgressCard({
    super.key,
    required this.task,
    this.onRetry,
    this.onCancel,
    this.onOpen,
  });

  final DownloadTask task;
  final VoidCallback? onRetry;
  final VoidCallback? onCancel;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final isAudio = task.type.isAudio;
    final isQueued = task.status == DownloadStatus.queued;
    final isFailed = task.status == DownloadStatus.failed;
    final isCompleted = task.status == DownloadStatus.completed;
    final percent = (task.progress * 100).round();

    return Material(
      color: AppColors.surfaceOf(context),
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.borderOf(context)),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            children: [
              Row(
                children: [
                  MediaThumbnail(type: task.type, size: 44, borderRadius: 12),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          task.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textOf(context),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            PlatformIconBox(
                              platform: task.platform,
                              size: 14,
                              borderRadius: 4,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                task.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.mutedOf(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (!isCompleted) ...[
                    if (isFailed && onRetry != null) ...[
                      _TinyActionCircle(
                        icon: Icons.refresh_rounded,
                        color: AppColors.accentTextOf(context),
                        bgColor: AppColors.surfaceTintOf(context),
                        onTap: onRetry,
                      ),
                      const SizedBox(width: 8),
                    ],
                    _TinyActionCircle(
                      icon: Icons.close_rounded,
                      color: AppColors.danger,
                      bgColor: AppColors.dangerBg,
                      onTap: onCancel,
                    ),
                  ] else
                    const Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.success,
                      size: 22,
                    ),
                ],
              ),
              if (!isCompleted) ...[
                const SizedBox(height: AppSpacing.md),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: LinearProgressIndicator(
                    value: isQueued || task.converting ? null : task.progress,
                    minHeight: 5.5,
                    backgroundColor: AppColors.surfaceMutedOf(context),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isAudio ? AppColors.audioStart : AppColors.accent,
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                if (task.converting && !isFailed)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      percent > 0 && percent < 100
                          ? 'A converter no servidor… $percent%'
                          : 'A converter no servidor…',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.accentTextOf(context),
                      ),
                    ),
                  )
                else if (isFailed || isQueued)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      task.speedLabel,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: isFailed
                            ? AppColors.danger
                            : AppColors.mutedOf(context),
                      ),
                    ),
                  )
                else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        task.totalMb > 0
                            ? '$percent% · ${task.downloadedMb.toStringAsFixed(1)} de ${task.totalMb.toStringAsFixed(1)} MB'
                            : '$percent%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.accentTextOf(context),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          [task.speedLabel, task.etaLabel]
                              .where((v) => v.isNotEmpty)
                              .join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.mutedOf(context),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TinyActionCircle extends StatelessWidget {
  const _TinyActionCircle({
    required this.icon,
    required this.color,
    required this.bgColor,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final Color bgColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bgColor,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 30,
          height: 30,
          child: Icon(icon, size: 17, color: color),
        ),
      ),
    );
  }
}
