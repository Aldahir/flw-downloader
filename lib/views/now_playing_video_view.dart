import 'dart:io';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';
import '../models/media_models.dart';
import '../services/api_service.dart';
import '../services/download_manager.dart';
import '../services/platform_bridge.dart';
import '../services/player_service.dart';
import '../controllers/app_settings_controller.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/platform_badge.dart';
import '../widgets/status_banner.dart';

/// Real video player powered by `video_player`.
/// Plays the local file saved on device, or falls back to streaming GET /api/file/<id>
/// with the saved Bearer JWT header.
class NowPlayingVideoView extends StatefulWidget {
  const NowPlayingVideoView({
    super.key,
    required this.item,
  });

  final MediaItem item;

  @override
  State<NowPlayingVideoView> createState() => _NowPlayingVideoViewState();
}

class _NowPlayingVideoViewState extends State<NowPlayingVideoView>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  bool _initializing = true;
  bool _isLocal = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Um vídeo aberto substitui o que estiver a tocar.
    PlayerService.instance.player.pause();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    setState(() {
      _initializing = true;
      _error = null;
    });

    await _controller?.dispose();
    _controller = null;

    final path = widget.item.localPath;
    VideoPlayerController next;
    try {
      if (path != null && path.isNotEmpty && await File(path).exists()) {
        _isLocal = true;
        next = VideoPlayerController.file(File(path));
      } else {
        _isLocal = false;
        final streamUrl = ApiService.instance.fileUrlForJob(widget.item.id);
        next = VideoPlayerController.networkUrl(
          Uri.parse(streamUrl),
          httpHeaders: ApiService.instance.authHeaders,
        );
      }

      await next.initialize();
      next.addListener(_onPlayerUpdate);
      await next.play();
      if (!mounted) {
        await next.dispose();
        return;
      }
      setState(() {
        _controller = next;
        _initializing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _error =
            'Não foi possível reproduzir o vídeo. Verifica se o ficheiro existe no telemóvel ou se o servidor está disponível.';
      });
    }
  }

  void _onPlayerUpdate() {
    if (mounted) setState(() {});
  }

  /// Passa o som para o leitor da app, na mesma posição.
  void _continueInBackground() {
    final c = _controller;
    if (c == null || !c.value.isInitialized || !c.value.isPlaying) return;
    final position = c.value.position;
    c.pause();
    PlayerService.instance.playQueue([widget.item], position: position);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _continueInBackground();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (AppSettingsController.instance.isDownloaded(widget.item.id)) {
      _continueInBackground();
    }
    _controller?.removeListener(_onPlayerUpdate);
    _controller?.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _togglePlay() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    if (c.value.isPlaying) {
      await c.pause();
    } else {
      await c.play();
    }
  }

  Future<void> _seekBy(Duration delta) async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    final target = c.value.position + delta;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > c.value.duration ? c.value.duration : target);
    await c.seekTo(clamped);
  }

  Future<void> _shareFile() async {
    final path = widget.item.localPath;
    if (path != null && await File(path).exists()) {
      await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
    } else if (widget.item.sourceUrl != null) {
      await SharePlus.instance.share(ShareParams(text: widget.item.sourceUrl!));
    }
  }

  Future<void> _openFile() async {
    var path = widget.item.localPath;
    if (path == null || !await File(path).exists()) {
      final res = await DownloadManager.instance.saveToDevice(widget.item);
      if (!mounted) return;
      if (!res.ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(res.message),
          ),
        );
        return;
      }
      path = res.path!;
    }
    await OpenFilex.open(path);
  }

  Future<void> _deleteItem() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Apagar vídeo?'),
        content: const Text(
          'O vídeo será removido da lista e do armazenamento do telemóvel.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _controller?.pause();
      await DownloadManager.instance.delete(widget.item.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final c = _controller;
    final initialized = c != null && c.value.isInitialized;
    final isPlaying = initialized && c.value.isPlaying;
    final position = initialized ? c.value.position : Duration.zero;
    final total = initialized ? c.value.duration : item.duration;
    final maxMs = total.inMilliseconds > 0 ? total.inMilliseconds : 1;
    final sliderValue = (position.inMilliseconds / maxMs).clamp(0.0, 1.0);

    final page = Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            VidSnapAppBar(
              title: 'A reproduzir',
              trailing: initialized && PlatformBridge.instance.supported
                  ? CircleIconButton(
                      icon: Icons.picture_in_picture_alt_rounded,
                      tooltip: 'Janela flutuante',
                      onTap: () =>
                          PlatformBridge.instance.enterPip(c.value.size),
                    )
                  : null,
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xs,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StatusBanner(
                      text: _isLocal
                          ? 'Guardado no telemóvel · reprodução local'
                          : 'Reprodução via API local (stream)',
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // Real video surface
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      child: AspectRatio(
                        aspectRatio: initialized && c.value.aspectRatio > 0
                            ? c.value.aspectRatio
                            : 16 / 10,
                        child: Container(
                          color: Colors.black,
                          child: _initializing
                              ? const Center(
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                  ),
                                )
                              : _error != null
                                  ? Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Icon(
                                            Icons.error_outline_rounded,
                                            color: Colors.white70,
                                            size: 36,
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            _error!,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 12,
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          FilledButton.tonal(
                                            onPressed: _initPlayer,
                                            child:
                                                const Text('Tentar novamente'),
                                          ),
                                        ],
                                      ),
                                    )
                                  : GestureDetector(
                                      onTap: _togglePlay,
                                      child: Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          VideoPlayer(c!),
                                          if (!isPlaying)
                                            Container(
                                              width: 58,
                                              height: 58,
                                              decoration: const BoxDecoration(
                                                color: Colors.black54,
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Icon(
                                                Icons.play_arrow_rounded,
                                                size: 34,
                                                color: Colors.white,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    Text(
                      item.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        PlatformIconBox(
                          platform: item.platform,
                          size: 20,
                          borderRadius: 5,
                        ),
                        _MetaPill(label: item.type.formatLabel),
                        _MetaPill(label: item.qualityLabel),
                        _MetaPill(label: item.formattedSize),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 14,
                        ),
                        activeTrackColor: AppColors.accent,
                        inactiveTrackColor: AppColors.surfaceMutedOf(context),
                        thumbColor: AppColors.accent,
                      ),
                      child: Slider(
                        value: sliderValue,
                        onChanged: initialized
                            ? (v) => c.seekTo(
                                  Duration(milliseconds: (maxMs * v).round()),
                                )
                            : null,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _formatDuration(position),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Text(
                            _formatDuration(total),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          iconSize: 28,
                          color: AppColors.textOf(context),
                          onPressed: initialized
                              ? () => _seekBy(const Duration(seconds: -10))
                              : null,
                          icon: const Icon(Icons.replay_10_rounded),
                        ),
                        const SizedBox(width: AppSpacing.lg),
                        Container(
                          width: 60,
                          height: 60,
                          decoration: const BoxDecoration(
                            gradient: AppColors.videoGradient,
                            shape: BoxShape.circle,
                            boxShadow: AppShadows.accentButton,
                          ),
                          child: IconButton(
                            onPressed: initialized ? _togglePlay : _initPlayer,
                            iconSize: 30,
                            color: AppColors.onAccent,
                            icon: Icon(
                              isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.lg),
                        IconButton(
                          iconSize: 28,
                          color: AppColors.textOf(context),
                          onPressed: initialized
                              ? () => _seekBy(const Duration(seconds: 10))
                              : null,
                          icon: const Icon(Icons.forward_10_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xxl),

                    Row(
                      children: [
                        _ActionTile(
                          icon: Icons.share_outlined,
                          label: 'Partilhar',
                          color: AppColors.accentTextOf(context),
                          onTap: _shareFile,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        _ActionTile(
                          icon: Icons.folder_open_outlined,
                          label: 'Abrir',
                          color: AppColors.accentTextOf(context),
                          onTap: _openFile,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        _ActionTile(
                          icon: Icons.delete_outline_rounded,
                          label: 'Apagar',
                          color: AppColors.danger,
                          onTap: _deleteItem,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return ValueListenableBuilder<bool>(
      valueListenable: PlatformBridge.instance.inPip,
      builder: (context, pip, _) => pip && initialized
          ? ColoredBox(
              color: Colors.black,
              child: Center(
                child: AspectRatio(
                  aspectRatio: c.value.aspectRatio,
                  child: VideoPlayer(c),
                ),
              ),
            )
          : page,
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.surfaceTintOf(context),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppColors.accentTextOf(context),
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.borderOf(context)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(height: 5),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: color == AppColors.danger
                        ? AppColors.danger
                        : AppColors.textOf(context),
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
