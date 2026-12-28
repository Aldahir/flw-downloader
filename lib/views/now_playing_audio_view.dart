import 'dart:io';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:share_plus/share_plus.dart';
import '../controllers/app_settings_controller.dart';
import '../models/media_models.dart';
import '../services/platform_bridge.dart';
import '../services/player_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import 'playlists_view.dart';

/// Ecrã do leitor de áudio. A reprodução pertence ao [PlayerService]: sair deste
/// ecrã não a interrompe.
class NowPlayingAudioView extends StatefulWidget {
  const NowPlayingAudioView({
    super.key,
    required this.item,
    this.queue,
  });

  final MediaItem item;

  /// Lista de onde o item foi aberto, para os botões anterior e seguinte.
  final List<MediaItem>? queue;

  @override
  State<NowPlayingAudioView> createState() => _NowPlayingAudioViewState();
}

class _NowPlayingAudioViewState extends State<NowPlayingAudioView> {
  final _service = PlayerService.instance;
  double? _dragging;

  @override
  void initState() {
    super.initState();
    _service.playItem(widget.item, within: widget.queue);
  }

  String _format(Duration d) {
    final h = d.inHours;
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  Future<void> _share(MediaItem item) async {
    final path = item.localPath;
    if (path != null && await File(path).exists()) {
      await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
    } else if (item.sourceUrl != null) {
      await SharePlus.instance.share(ShareParams(text: item.sourceUrl!));
    }
  }

  void _showQueue() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => ListenableBuilder(
        listenable: _service,
        builder: (context, _) => ListView.builder(
          shrinkWrap: true,
          itemCount: _service.queue.length,
          itemBuilder: (context, i) {
            final item = _service.queue[i];
            final playing = _service.player.currentIndex == i;
            return ListTile(
              selected: playing,
              leading: Icon(playing
                  ? Icons.equalizer_rounded
                  : Icons.music_note_rounded),
              title: Text(item.title,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () => _service.player.seek(Duration.zero, index: i),
            );
          },
        ),
      ),
    );
  }

  Widget _seekBar() {
    final player = _service.player;
    return StreamBuilder<Duration>(
      stream: player.positionStream,
      builder: (context, snapshot) {
        final total = player.duration ?? Duration.zero;
        final at = snapshot.data ?? player.position;
        final max = total.inMilliseconds > 0 ? total.inMilliseconds : 1;
        final value = _dragging ?? (at.inMilliseconds / max).clamp(0.0, 1.0);
        final muted = Theme.of(context).textTheme.bodySmall;
        return Column(
          children: [
            Slider(
              value: value,
              activeColor: AppColors.accent,
              inactiveColor: AppColors.surfaceMutedOf(context),
              onChanged: (v) => setState(() => _dragging = v),
              onChangeEnd: (v) async {
                await player.seek(Duration(milliseconds: (max * v).round()));
                if (mounted) setState(() => _dragging = null);
              },
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_format(Duration(milliseconds: (max * value).round())),
                      style: muted),
                  Text(_format(total), style: muted),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: ListenableBuilder(
          listenable:
              Listenable.merge([_service, AppSettingsController.instance]),
          builder: (context, _) {
            final item = _service.current ?? widget.item;
            final player = _service.player;
            final loading =
                player.processingState == ProcessingState.loading ||
                    player.processingState == ProcessingState.buffering;
            final on = AppColors.accent;
            final off = AppColors.mutedOf(context);

            return Column(
              children: [
                VidSnapAppBar(
                  title: 'A reproduzir',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (PlatformBridge.instance.supported) ...[
                        CircleIconButton(
                          icon: Icons.picture_in_picture_alt_rounded,
                          tooltip: 'Leitor flutuante',
                          onTap: () => PlatformBridge.instance
                              .toggleOverlay(context),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                      ],
                      CircleIconButton(
                        icon: Icons.queue_music_rounded,
                        tooltip: 'Fila',
                        onTap: _showQueue,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: AppColors.albumArtGradient,
                            borderRadius: BorderRadius.circular(28),
                            boxShadow: AppShadows.card,
                          ),
                          child: Center(
                            child: loading
                                ? const CircularProgressIndicator(
                                    color: Colors.white)
                                : Icon(
                                    item.type.isAudio
                                        ? Icons.music_note_rounded
                                        : Icons.movie_rounded,
                                    size: 96,
                                    color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_service.error != null)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Text(_service.error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.danger)),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl, AppSpacing.lg, AppSpacing.sm, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium
                                    ?.copyWith(fontSize: 19)),
                            const SizedBox(height: 4),
                            Text(
                                '${item.platform.label} · ${item.summaryMeta}',
                                style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Gosto',
                        color: AppSettingsController.instance.isLiked(item.id)
                            ? on
                            : off,
                        icon: Icon(
                            AppSettingsController.instance.isLiked(item.id)
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded),
                        onPressed: () => AppSettingsController.instance
                            .toggleLike(item.id),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                _seekBar(),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      tooltip: 'Aleatório',
                      color: player.shuffleModeEnabled ? on : off,
                      icon: const Icon(Icons.shuffle_rounded),
                      onPressed: _service.toggleShuffle,
                    ),
                    IconButton(
                      tooltip: 'Anterior',
                      iconSize: 36,
                      icon: const Icon(Icons.skip_previous_rounded),
                      onPressed: player.hasPrevious
                          ? player.seekToPrevious
                          : () => player.seek(Duration.zero),
                    ),
                    IconButton.filled(
                      tooltip: _service.isPlaying ? 'Pausar' : 'Tocar',
                      iconSize: 38,
                      style: IconButton.styleFrom(
                        backgroundColor: on,
                        foregroundColor: AppColors.onAccent,
                        padding: const EdgeInsets.all(14),
                      ),
                      icon: Icon(_service.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded),
                      onPressed: _service.error != null
                          ? () => _service.playQueue([item])
                          : _service.toggle,
                    ),
                    IconButton(
                      tooltip: 'Seguinte',
                      iconSize: 36,
                      icon: const Icon(Icons.skip_next_rounded),
                      onPressed: player.hasNext ? player.seekToNext : null,
                    ),
                    IconButton(
                      tooltip: 'Repetir',
                      color: player.loopMode == LoopMode.off ? off : on,
                      icon: Icon(player.loopMode == LoopMode.one
                          ? Icons.repeat_one_rounded
                          : Icons.repeat_rounded),
                      onPressed: _service.cycleRepeat,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      tooltip: 'Recuar 10 segundos',
                      icon: const Icon(Icons.replay_10_rounded),
                      onPressed: () =>
                          _service.seekBy(const Duration(seconds: -10)),
                    ),
                    PopupMenuButton<double>(
                      tooltip: 'Velocidade',
                      initialValue: player.speed,
                      onSelected: player.setSpeed,
                      itemBuilder: (_) => [
                        for (final v in const [0.75, 1.0, 1.25, 1.5, 2.0])
                          PopupMenuItem(value: v, child: Text('${v}x')),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        child: Text('${player.speed}x',
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                    PopupMenuButton<int>(
                      tooltip: 'Temporizador',
                      icon: Icon(Icons.bedtime_outlined,
                          color: _service.sleepAt == null ? null : on),
                      onSelected: (m) => _service.setSleepTimer(
                          m == 0 ? null : Duration(minutes: m)),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 15, child: Text('Parar em 15 min')),
                        PopupMenuItem(value: 30, child: Text('Parar em 30 min')),
                        PopupMenuItem(value: 60, child: Text('Parar em 1 hora')),
                        PopupMenuItem(value: 0, child: Text('Desligar')),
                      ],
                    ),
                    IconButton(
                      tooltip: 'Adicionar a playlist',
                      icon: const Icon(Icons.playlist_add_rounded),
                      onPressed: () => showAddToPlaylist(context, item),
                    ),
                    IconButton(
                      tooltip: 'Partilhar',
                      icon: const Icon(Icons.share_outlined),
                      onPressed: () => _share(item),
                    ),
                    IconButton(
                      tooltip: 'Avançar 10 segundos',
                      icon: const Icon(Icons.forward_10_rounded),
                      onPressed: () =>
                          _service.seekBy(const Duration(seconds: 10)),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
            );
          },
        ),
      ),
    );
  }
}
