import 'package:flutter/material.dart';
import '../services/download_manager.dart';
import '../controllers/app_settings_controller.dart';
import '../l10n/app_strings.dart';
import '../models/media_models.dart';
import '../theme/app_tokens.dart';
import '../widgets/account_icon_button.dart';
import '../widgets/app_header.dart';
import '../widgets/media_action_dialog.dart';
import '../widgets/media_item_card.dart';
import '../widgets/segmented_tabs.dart';
import 'now_playing_audio_view.dart';
import 'now_playing_video_view.dart';
import 'playlists_view.dart';

/// Downloads library screen with filter tabs, search toggle, storage bar, and long-press actions.
class DownloadsView extends StatefulWidget {
  const DownloadsView({super.key});

  @override
  State<DownloadsView> createState() => _DownloadsViewState();
}

class _DownloadsViewState extends State<DownloadsView> {
  int _filterIndex = 0; // 0: All, 1: Videos, 2: MP3
  bool _showSearch = false;
  String _searchQuery = '';

  List<MediaItem> _filterItems(List<MediaItem> source) {
    return source.where((item) {
      if (_filterIndex == 1 && item.type != MediaType.video) return false;
      if (_filterIndex == 2 && item.type != MediaType.audio) return false;
      if (_searchQuery.isNotEmpty &&
          !item.title.toLowerCase().contains(_searchQuery.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();
  }

  void _openPlayer(MediaItem item) {
    final audio = _filterItems(AppSettingsController.instance.downloads)
        .where((e) => e.type.isAudio)
        .toList();
    final Widget destination = item.type.isAudio
        ? NowPlayingAudioView(item: item, queue: audio)
        : NowPlayingVideoView(item: item);
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => destination),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final controller = AppSettingsController.instance;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final items = _filterItems(controller.downloads);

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
                // Title + Search icon
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.navDownloads,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    Row(
                      children: [
                        CircleIconButton(
                          icon: _showSearch
                              ? Icons.close_rounded
                              : Icons.search_rounded,
                          tooltip: 'Procurar downloads',
                          backgroundColor: AppColors.surfaceOf(context),
                          iconColor: AppColors.textOf(context),
                          onTap: () {
                            setState(() {
                              _showSearch = !_showSearch;
                              if (!_showSearch) _searchQuery = '';
                            });
                          },
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        CircleIconButton(
                          icon: Icons.queue_music_rounded,
                          tooltip: 'Playlists',
                          backgroundColor: AppColors.surfaceOf(context),
                          iconColor: AppColors.textOf(context),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => const PlaylistsView()),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        const AccountIconButton(),
                      ],
                    ),
                  ],
                ),

                if (_showSearch) ...[
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceOf(context),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.borderOf(context)),
                    ),
                    child: TextField(
                      autofocus: true,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: TextStyle(
                        fontSize: 13.5,
                        color: AppColors.textOf(context),
                      ),
                      decoration: InputDecoration(
                        hintText: 'Procurar vídeos ou áudios...',
                        border: InputBorder.none,
                        icon: Icon(
                          Icons.search_rounded,
                          size: 18,
                          color: AppColors.mutedOf(context),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),

                // Filter segmented tabs
                SegmentedPillTabs(
                  labels: const ['Todos', 'Vídeos', 'MP3'],
                  selectedIndex: _filterIndex,
                  onChanged: (index) => setState(() => _filterIndex = index),
                ),
                const SizedBox(height: AppSpacing.lg),

                // Real persisted storage usage card
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceOf(context),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: AppColors.borderOf(context)),
                    boxShadow:
                        AppColors.isDark(context) ? null : AppShadows.card,
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Armazenamento registado',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textOf(context),
                            ),
                          ),
                          Text(
                            '${controller.downloads.length} itens · ${controller.totalStorageMb.toStringAsFixed(1)} MB',
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      fontSize: 11.5,
                                    ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        child: SizedBox(
                          height: 6,
                          child: Stack(
                            children: [
                              Container(
                                color: AppColors.surfaceMutedOf(context),
                              ),
                              FractionallySizedBox(
                                widthFactor: (controller.totalStorageMb / 1024)
                                    .clamp(0.0, 1.0),
                                child: Container(
                                  decoration: const BoxDecoration(
                                    gradient: AppColors.brandGradient,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // Media items list
                if (items.isEmpty)
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: AppSpacing.xxxl),
                    child: Center(
                      child: Text(
                        'Nenhum download encontrado.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  )
                else
                  ...items.map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: MediaItemCard(
                        item: item,
                        isLiked: controller.isLiked(item.id),
                        isSaved: controller.isSavedForLater(item.id),
                        onTap: () => _openPlayer(item),
                        onConvert: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final message = await DownloadManager.instance
                              .convertToMp3(item);
                          messenger.showSnackBar(
                              SnackBar(content: Text(message)));
                        },
                        onLongPress: () => showMediaActionDialog(
                          context: context,
                          item: item,
                          isDownloaded: true,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
