import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import '../models/media_models.dart';
import '../services/api_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/audio_waveform.dart';
import '../widgets/status_banner.dart';

/// Real MP3 audio player powered by `just_audio`.
/// Plays the local file saved on device, or streams GET /api/file/<id> with Bearer auth.
class NowPlayingAudioView extends StatefulWidget {
  const NowPlayingAudioView({
    super.key,
    required this.item,
  });

  final MediaItem item;

  @override
  State<NowPlayingAudioView> createState() => _NowPlayingAudioViewState();
}

class _NowPlayingAudioViewState extends State<NowPlayingAudioView> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;
  StreamSubscription<PlayerState>? _stateSub;

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _isPlaying = false;
  bool _loading = true;
  bool _isLocal = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _duration = widget.item.duration;
    _posSub = _player.positionStream.listen((p) {
      if (mounted) setState(() => _position = p);
    });
    _durSub = _player.durationStream.listen((d) {
      if (mounted && d != null) setState(() => _duration = d);
    });
    _stateSub = _player.playerStateStream.listen((s) {
      if (mounted) setState(() => _isPlaying = s.playing);
    });
    _initAudio();
  }

  Future<void> _initAudio() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final path = widget.item.localPath;
      if (path != null && path.isNotEmpty && await File(path).exists()) {
        _isLocal = true;
        await _player.setFilePath(path);
      } else {
        _isLocal = false;
        await _player.setUrl(
          ApiService.instance.fileUrlForJob(widget.item.id),
          headers: ApiService.instance.authHeaders,
        );
      }
      if (!mounted) return;
      setState(() => _loading = false);
      await _player.play();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'Não foi possível reproduzir o áudio. Verifica o ficheiro ou a ligação ao servidor.';
      });
    }
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _durSub?.cancel();
    _stateSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _togglePlay() async {
    if (_isPlaying) {
      await _player.pause();
    } else {
      await _player.play();
    }
  }

  Future<void> _seekBy(Duration delta) async {
    final target = _position + delta;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > _duration ? _duration : target);
    await _player.seek(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final maxMs = _duration.inMilliseconds > 0 ? _duration.inMilliseconds : 1;
    final fraction = (_position.inMilliseconds / maxMs).clamp(0.0, 1.0);

    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            const VidSnapAppBar(title: 'A reproduzir'),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xs,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                child: Column(
                  children: [
                    StatusBanner(
                      text: _isLocal
                          ? 'MP3 guardado · ${item.qualityLabel} · ${item.formattedSize}'
                          : 'Reprodução via API local (stream)',
                    ),
                    const SizedBox(height: AppSpacing.xxxl),

                    Container(
                      width: 210,
                      height: 210,
                      decoration: BoxDecoration(
                        gradient: AppColors.albumArtGradient,
                        borderRadius: BorderRadius.circular(32),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x33192038),
                            blurRadius: 28,
                            offset: Offset(0, 14),
                          ),
                        ],
                      ),
                      child: Center(
                        child: _loading
                            ? const CircularProgressIndicator(
                                color: Colors.white,
                              )
                            : const Icon(
                                Icons.music_note_rounded,
                                size: 86,
                                color: Colors.white,
                              ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxl),

                    if (_error != null) ...[
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.danger,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextButton(
                        onPressed: _initAudio,
                        child: const Text('Tentar novamente'),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],

                    Text(
                      item.title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontSize: 21,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${item.platform.label} · ${item.subtitleTag}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 13,
                          ),
                    ),
                    const SizedBox(height: AppSpacing.xxl),

                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      child: AudioWaveform(progress: fraction, height: 42),
                    ),
                    const SizedBox(height: AppSpacing.sm),

                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3.5,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 14,
                        ),
                        activeTrackColor: AppColors.accentPink,
                        inactiveTrackColor: AppColors.surfaceMutedOf(context),
                        thumbColor: AppColors.accentPink,
                      ),
                      child: Slider(
                        value: fraction,
                        onChanged: !_loading
                            ? (v) => _player.seek(
                                  Duration(milliseconds: (maxMs * v).round()),
                                )
                            : null,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _formatDuration(_position),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Text(
                            _formatDuration(_duration),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          iconSize: 28,
                          color: AppColors.textOf(context),
                          onPressed: !_loading
                              ? () => _seekBy(const Duration(seconds: -10))
                              : null,
                          icon: const Icon(Icons.replay_10_rounded),
                        ),
                        const SizedBox(width: AppSpacing.lg),
                        Container(
                          width: 62,
                          height: 62,
                          decoration: const BoxDecoration(
                            gradient: AppColors.audioGradient,
                            shape: BoxShape.circle,
                            boxShadow: AppShadows.audioButton,
                          ),
                          child: IconButton(
                            onPressed: _error != null ? _initAudio : _togglePlay,
                            iconSize: 30,
                            color: AppColors.onAccent,
                            icon: Icon(
                              _isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.lg),
                        IconButton(
                          iconSize: 28,
                          color: AppColors.textOf(context),
                          onPressed: !_loading
                              ? () => _seekBy(const Duration(seconds: 10))
                              : null,
                          icon: const Icon(Icons.forward_10_rounded),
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
  }
}
