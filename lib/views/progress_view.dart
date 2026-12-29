import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../models/media_models.dart';
import '../services/download_manager.dart';
import '../theme/app_tokens.dart';
import '../widgets/account_icon_button.dart';
import '../widgets/ad_carousel.dart';
import '../widgets/circular_progress_ring.dart';
import '../widgets/download_progress_card.dart';
import '../widgets/media_item_card.dart';
import '../widgets/segmented_tabs.dart';
import 'now_playing_audio_view.dart';
import 'now_playing_video_view.dart';

/// Downloads em curso e concluídos. O acompanhamento é feito pelo
/// [DownloadManager].
class ProgressView extends StatefulWidget {
  const ProgressView({super.key});

  @override
  State<ProgressView> createState() => _ProgressViewState();
}

class _ProgressViewState extends State<ProgressView> {
  int _tabIndex = 0;

  void _openPlayer(MediaItem item) {
    final Widget destination = item.type.isAudio
        ? NowPlayingAudioView(item: item)
        : NowPlayingVideoView(item: item);
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => destination),
    );
  }

  Future<void> _retry(DownloadTask task) async {
    final message = await DownloadManager.instance.retry(task);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppSettingsController.instance;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final activeTasks = controller.activeTasks;
        final completedItems = controller.downloads;
        final downloadingCount = activeTasks
            .where((t) => t.status == DownloadStatus.downloading)
            .length;
        final running =
            activeTasks.where((t) => t.status != DownloadStatus.queued).toList();
        final overallProgress = running.isEmpty
            ? 0.0
            : running.fold<double>(0, (acc, t) => acc + t.progress) /
                running.length;
        final speedSummary = activeTasks.isNotEmpty &&
                activeTasks.first.speedLabel.isNotEmpty
            ? activeTasks.first.speedLabel
            : (downloadingCount > 0 ? 'A transferir...' : 'Sem atividade');

        return SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.xxl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Progresso',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceTintOf(context),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            '$downloadingCount em curso',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.accentTextOf(context),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        const AccountIconButton(),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                const AdCarousel('progress_banner'),

                SegmentedPillTabs(
                  labels: [
                    'Em curso (${activeTasks.length})',
                    'Concluídos (${completedItems.length})',
                  ],
                  selectedIndex: _tabIndex,
                  onChanged: (index) => setState(() => _tabIndex = index),
                ),
                const SizedBox(height: AppSpacing.lg),

                if (_tabIndex == 0) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      gradient: AppColors.brandGradient,
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      boxShadow: AppShadows.accentButton,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'A descarregar $downloadingCount ficheiro(s)',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.92),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                speedSummary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.onAccent,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Estado da fila',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        CircularProgressRing(progress: overallProgress),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  if (activeTasks.isEmpty)
                    Padding(
                      padding:
                          const EdgeInsets.symmetric(vertical: AppSpacing.xxxl),
                      child: Center(
                        child: Text(
                          'Sem transferências ativas neste momento.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    )
                  else
                    ...activeTasks.map(
                      (task) => Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: DownloadProgressCard(
                          task: task,
                          onRetry: () => _retry(task),
                          onCancel: () =>
                              DownloadManager.instance.cancel(task.id),
                        ),
                      ),
                    ),
                ] else ...[
                  if (completedItems.isEmpty)
                    Padding(
                      padding:
                          const EdgeInsets.symmetric(vertical: AppSpacing.xxxl),
                      child: Center(
                        child: Text(
                          'Ainda não há downloads concluídos.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    )
                  else
                    ...completedItems.map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: MediaItemCard(
                          item: item,
                          isLiked: controller.isLiked(item.id),
                          isSaved: controller.isSavedForLater(item.id),
                          onTap: () => _openPlayer(item),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
