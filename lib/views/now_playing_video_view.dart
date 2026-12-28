import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'now_playing_audio_view.dart';
import 'playlists_view.dart';

/// Proporção com que o vídeo é mostrado.
enum VideoFit {
  contain('Original', null),
  cover('Preencher o ecrã', null),
  stretch('Esticar', null),
  wide('16:9', 16 / 9),
  classic('4:3', 4 / 3),
  square('1:1', 1),
  cinema('21:9', 21 / 9);

  const VideoFit(this.label, this.ratio);

  final String label;
  final double? ratio;
}

/// Leitor de vídeo em ecrã inteiro. Toca o ficheiro guardado no telemóvel ou,
/// se não existir, o `GET /api/file/<id>`.
///
/// Ao sair da app (ou deste ecrã) o som passa para o [PlayerService]; ao voltar,
/// o vídeo retoma na mesma posição.
class NowPlayingVideoView extends StatefulWidget {
  const NowPlayingVideoView({super.key, required this.item});

  final MediaItem item;

  /// Vídeo que já está aberto, para as ligações não abrirem outro por cima.
  static String? openItemId;

  @override
  State<NowPlayingVideoView> createState() => _NowPlayingVideoViewState();
}

class _NowPlayingVideoViewState extends State<NowPlayingVideoView>
    with WidgetsBindingObserver {
  static VideoFit _fit = VideoFit.contain;

  late MediaItem _item = widget.item;
  VideoPlayerController? _controller;
  String? _error;
  int _generation = 0;

  bool _controls = true;
  bool _locked = false;
  bool _muted = false;
  bool _keepingScreenOn = false;
  double _speed = 1;
  double _zoom = 1;
  double _zoomStart = 1;
  Offset _pan = Offset.zero;
  Timer? _hideTimer;
  Offset _doubleTapAt = Offset.zero;

  /// Passagem do som para o leitor de áudio enquanto a app está escondida.
  Future<void>? _handoff;

  /// Cor da barra de estado a repor ao sair (o leitor usa ícones claros).
  SystemUiOverlayStyle _outside = SystemUiOverlayStyle.dark;

  bool get _ready => _controller?.value.isInitialized ?? false;

  /// Os vídeos da biblioteca, para "anterior" e "seguinte".
  List<MediaItem> get _videos => [
        for (final e in AppSettingsController.instance.downloads)
          if (!e.type.isAudio) e
      ];

  MediaItem? _neighbour(int step) {
    final list = _videos;
    final i = list.indexWhere((e) => e.id == _item.id);
    final j = i + step;
    return i < 0 || j < 0 || j >= list.length ? null : list[j];
  }

  @override
  void initState() {
    super.initState();
    NowPlayingVideoView.openItemId = _item.id;
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _outside = Theme.of(context).brightness == Brightness.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final old = _controller;
    setState(() {
      _controller = null;
      _error = null;
      _zoom = 1;
      _pan = Offset.zero;
    });
    old?.removeListener(_onTick);
    await old?.dispose();

    // Se este vídeo já estava a tocar só em áudio, continua de onde ia.
    final audio = PlayerService.instance;
    var from = Duration.zero;
    if (audio.current?.id == _item.id) {
      from = audio.player.position;
      await audio.stop();
    } else {
      await audio.player.pause();
    }

    final path = _item.localPath;
    final options = VideoPlayerOptions(allowBackgroundPlayback: true);
    VideoPlayerController? next;
    try {
      if (path != null && path.isNotEmpty && await File(path).exists()) {
        next = VideoPlayerController.file(File(path),
            videoPlayerOptions: options);
      } else {
        next = VideoPlayerController.networkUrl(
          Uri.parse(ApiService.instance.fileUrlForJob(_item.id)),
          httpHeaders: ApiService.instance.authHeaders,
          videoPlayerOptions: options,
        );
      }
      await next.initialize();
      if (!mounted || generation != _generation) {
        await next.dispose();
        return;
      }
      if (from > Duration.zero && from < next.value.duration) {
        await next.seekTo(from);
      }
      await next.setVolume(_muted ? 0 : 1);
      await next.setPlaybackSpeed(_speed);
      await next.play();
      next.addListener(_onTick);
      setState(() => _controller = next);
      _scheduleHide();
    } catch (_) {
      await next?.dispose();
      if (!mounted || generation != _generation) return;
      setState(() {
        _controls = true;
        _error = 'Não foi possível reproduzir o vídeo. Verifica se o ficheiro '
            'existe no telemóvel ou se o servidor está disponível.';
      });
    }
  }

  void _onTick() {
    if (!mounted) return;
    final playing = _controller?.value.isPlaying ?? false;
    if (playing != _keepingScreenOn) {
      _keepingScreenOn = playing;
      PlatformBridge.instance.keepScreenOn(playing);
    }
    setState(() {});
  }

  /// Passa o som para o leitor da app, na mesma posição.
  Future<void>? _toAudio() {
    final c = _controller;
    if (c == null || !c.value.isInitialized || !c.value.isPlaying) return null;
    final position = c.value.position;
    c.pause();
    return PlayerService.instance.playQueue([_item], position: position);
  }

  /// Traz o vídeo de volta, na posição em que o áudio vai.
  Future<void> _fromAudio() async {
    final handoff = _handoff;
    if (handoff == null) return;
    _handoff = null;
    await handoff;
    final audio = PlayerService.instance;
    final c = _controller;
    if (!mounted || c == null || audio.current?.id != _item.id) return;
    final position = audio.player.position;
    final playing = audio.isPlaying;
    await audio.stop();
    await c.seekTo(position);
    if (playing) await c.play();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _handoff ??= _toAudio();
    if (state == AppLifecycleState.resumed) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      _fromAudio();
    }
  }

  @override
  void dispose() {
    NowPlayingVideoView.openItemId = null;
    WidgetsBinding.instance.removeObserver(this);
    _hideTimer?.cancel();
    // Primeiro deixa de ouvir o vídeo: pausá-lo aqui chamaria setState num
    // ecrã que já está a ser destruído.
    _controller?.removeListener(_onTick);
    if (AppSettingsController.instance.isDownloaded(_item.id)) _toAudio();
    _controller?.dispose();
    PlatformBridge.instance.keepScreenOn(false);
    SystemChrome.setPreferredOrientations(const []);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(_outside);
    super.dispose();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && (_controller?.value.isPlaying ?? false)) {
        setState(() => _controls = false);
      }
    });
  }

  /// Faz `action` e mantém os controlos visíveis mais um pouco.
  void _act(VoidCallback action) {
    action();
    setState(() {});
    _scheduleHide();
  }

  void _togglePlay() {
    final c = _controller;
    if (c == null) return;
    if (c.value.isPlaying) {
      c.pause();
    } else {
      if (c.value.position >= c.value.duration) c.seekTo(Duration.zero);
      c.play();
    }
  }

  void _seekBy(int seconds) {
    final c = _controller;
    if (c == null) return;
    var target = c.value.position + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (target > c.value.duration) target = c.value.duration;
    c.seekTo(target);
  }

  void _open(MediaItem item) {
    _item = item;
    NowPlayingVideoView.openItemId = item.id;
    _load();
  }

  void _rotate() {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    SystemChrome.setPreferredOrientations(landscape
        ? const [DeviceOrientation.portraitUp]
        : const [
            DeviceOrientation.landscapeLeft,
            DeviceOrientation.landscapeRight,
          ]);
  }

  Future<T?> _sheet<T>(List<Widget> Function(BuildContext) children) {
    _hideTimer?.cancel();
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: children(ctx)),
        ),
      ),
    ).whenComplete(_scheduleHide);
  }

  Future<void> _chooseFit() async {
    final fit = await _sheet<VideoFit>((ctx) => [
          for (final f in VideoFit.values)
            ListTile(
              title: Text(f.label),
              trailing: f == _fit
                  ? const Icon(Icons.check_rounded, color: AppColors.accent)
                  : null,
              onTap: () => Navigator.pop(ctx, f),
            ),
        ]);
    if (fit == null || !mounted) return;
    setState(() {
      _fit = fit;
      _zoom = 1;
      _pan = Offset.zero;
    });
  }

  Future<void> _chooseSpeed() async {
    final speed = await _sheet<double>((ctx) => [
          for (final s in const [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
            ListTile(
              title: Text('${_speedLabel(s)}×'),
              trailing: s == _speed
                  ? const Icon(Icons.check_rounded, color: AppColors.accent)
                  : null,
              onTap: () => Navigator.pop(ctx, s),
            ),
        ]);
    if (speed == null || !mounted) return;
    setState(() => _speed = speed);
    await _controller?.setPlaybackSpeed(speed);
  }

  static String _speedLabel(double s) =>
      s == s.roundToDouble() ? '${s.round()}' : '$s';

  Future<void> _more() async {
    final action = await _sheet<Future<void> Function()>((ctx) => [
          ListTile(
            leading: const Icon(Icons.share_outlined),
            title: const Text('Partilhar'),
            onTap: () => Navigator.pop(ctx, _share),
          ),
          ListTile(
            leading: const Icon(Icons.folder_open_outlined),
            title: const Text('Abrir noutra aplicação'),
            onTap: () => Navigator.pop(ctx, _openExternally),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded,
                color: AppColors.danger),
            title: const Text('Apagar'),
            onTap: () => Navigator.pop(ctx, _delete),
          ),
        ]);
    if (mounted) await action?.call();
  }

  Future<void> _share() async {
    final path = _item.localPath;
    if (path != null && await File(path).exists()) {
      await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
    } else if (_item.sourceUrl != null) {
      await SharePlus.instance.share(ShareParams(text: _item.sourceUrl!));
    }
  }

  Future<void> _openExternally() async {
    var path = _item.localPath;
    if (path == null || !await File(path).exists()) {
      final res = await DownloadManager.instance.saveToDevice(_item);
      if (!mounted) return;
      if (!res.ok) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(res.message)));
        return;
      }
      path = res.path!;
    }
    await _controller?.pause();
    await OpenFilex.open(path);
  }

  Future<void> _delete() async {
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
    if (confirmed != true) return;
    await _controller?.pause();
    await DownloadManager.instance.delete(_item.id);
    if (mounted) Navigator.of(context).pop();
  }

  void _audioOnly() {
    final handoff = _toAudio() ??
        PlayerService.instance.playQueue([_item],
            position: _controller?.value.position ?? Duration.zero);
    final navigator = Navigator.of(context);
    handoff.then((_) {
      if (!mounted) return;
      navigator.pushReplacement(MaterialPageRoute(
          builder: (_) => NowPlayingAudioView(item: _item)));
    });
  }

  Widget _video(VideoPlayerController c) {
    final size = c.value.size;
    final original = c.value.aspectRatio > 0 ? c.value.aspectRatio : 16 / 9;
    Widget fitted(BoxFit fit) => SizedBox.expand(
          child: FittedBox(
            fit: fit,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: size.width > 0 ? size.width : 16,
              height: size.height > 0 ? size.height : 9,
              child: VideoPlayer(c),
            ),
          ),
        );
    return switch (_fit) {
      VideoFit.cover => fitted(BoxFit.cover),
      VideoFit.stretch => fitted(BoxFit.fill),
      _ => Center(
          child: AspectRatio(
              aspectRatio: _fit.ratio ?? original,
              child: fitted(BoxFit.fill)),
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return ValueListenableBuilder<bool>(
      valueListenable: PlatformBridge.instance.inPip,
      builder: (context, pip, _) {
        if (pip && c != null) {
          return ColoredBox(
            color: Colors.black,
            child: Center(
              child: AspectRatio(
                  aspectRatio: c.value.aspectRatio, child: VideoPlayer(c)),
            ),
          );
        }
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            backgroundColor: Colors.black,
            body: Stack(
              fit: StackFit.expand,
              children: [
                _surface(c),
                if (_error != null) _errorBox(),
                if (_locked)
                  _unlockButton()
                else
                  IgnorePointer(
                    ignoring: !_controls,
                    child: AnimatedOpacity(
                      opacity: _controls ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: _overlay(c),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Imagem e gestos: toque mostra controlos, duplo toque salta 10 s e a
  /// pinça amplia.
  Widget _surface(VideoPlayerController? c) {
    return LayoutBuilder(
      builder: (context, box) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(() => _controls = !_controls);
          _scheduleHide();
        },
        onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
        onDoubleTap: _locked
            ? null
            : () => _act(() {
                  final x = _doubleTapAt.dx / box.maxWidth;
                  if (x < 0.35) {
                    _seekBy(-10);
                  } else if (x > 0.65) {
                    _seekBy(10);
                  } else {
                    _togglePlay();
                  }
                }),
        onScaleStart: _locked ? null : (_) => _zoomStart = _zoom,
        onScaleUpdate: _locked
            ? null
            : (d) => setState(() {
                  _zoom = (_zoomStart * d.scale).clamp(1.0, 4.0);
                  final dx = box.maxWidth * (_zoom - 1) / 2;
                  final dy = box.maxHeight * (_zoom - 1) / 2;
                  final next = _pan + d.focalPointDelta;
                  _pan = Offset(
                      next.dx.clamp(-dx, dx), next.dy.clamp(-dy, dy));
                }),
        child: ClipRect(
          child: c == null
              ? Center(
                  child: _error == null
                      ? const CircularProgressIndicator(
                          color: AppColors.accentMid)
                      : null,
                )
              : Transform.translate(
                  offset: _pan,
                  child: Transform.scale(scale: _zoom, child: _video(c)),
                ),
        ),
      ),
    );
  }

  Widget _errorBox() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded,
                  color: Colors.white70, size: 40),
              const SizedBox(height: 12),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 16),
              FilledButton(
                  onPressed: _load, child: const Text('Tentar novamente')),
            ],
          ),
        ),
      );

  Widget _unlockButton() => SafeArea(
        child: Align(
          alignment: Alignment.centerLeft,
          child: AnimatedOpacity(
            opacity: _controls ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: IgnorePointer(
              ignoring: !_controls,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: IconButton.filled(
                  tooltip: 'Desbloquear',
                  style: IconButton.styleFrom(
                      backgroundColor: AppColors.accent),
                  color: Colors.white,
                  onPressed: () => _act(() => _locked = false),
                  icon: const Icon(Icons.lock_rounded),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _button(IconData icon, String tooltip, VoidCallback? onTap,
          {double size = 24}) =>
      IconButton(
        tooltip: tooltip,
        iconSize: size,
        color: Colors.white,
        disabledColor: Colors.white30,
        onPressed: onTap == null ? null : () => _act(onTap),
        icon: Icon(icon),
      );

  Widget _overlay(VideoPlayerController? c) {
    final previous = _neighbour(-1);
    final next = _neighbour(1);
    final ready = _ready && c != null;
    final position = ready ? c.value.position : Duration.zero;
    final total = ready ? c.value.duration : _item.duration;
    final maxMs = total.inMilliseconds > 0 ? total.inMilliseconds : 1;
    final playing = ready && c.value.isPlaying;

    Widget shade(AlignmentGeometry begin, AlignmentGeometry end,
            {required Widget child}) =>
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: begin,
              end: end,
              colors: const [Colors.black87, Colors.transparent],
            ),
          ),
          child: child,
        );

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        shade(
          Alignment.topCenter,
          Alignment.bottomCenter,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 20),
              child: Row(
                children: [
                  _button(Icons.arrow_back_rounded, 'Voltar',
                      () => Navigator.of(context).maybePop()),
                  Expanded(
                    child: Text(
                      _item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w600),
                    ),
                  ),
                  _button(Icons.playlist_add_rounded, 'Juntar a uma lista',
                      () => showAddToPlaylist(context, _item)),
                  _button(
                    _muted
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                    _muted ? 'Ligar o som' : 'Silenciar',
                    () {
                      _muted = !_muted;
                      _controller?.setVolume(_muted ? 0 : 1);
                    },
                  ),
                  _button(Icons.screen_rotation_rounded, 'Rodar', _rotate),
                ],
              ),
            ),
          ),
        ),
        shade(
          Alignment.bottomCenter,
          Alignment.topCenter,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 24, 12, 8),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      _button(Icons.headphones_rounded, 'Só áudio',
                          ready ? _audioOnly : null),
                      TextButton(
                        onPressed: _chooseSpeed,
                        child: Text('${_speedLabel(_speed)}×',
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700)),
                      ),
                      if (PlatformBridge.instance.supported)
                        _button(
                          Icons.picture_in_picture_alt_rounded,
                          'Janela flutuante',
                          ready
                              ? () => PlatformBridge.instance
                                  .enterPip(c.value.size)
                              : null,
                        ),
                      _button(Icons.more_horiz_rounded, 'Mais opções', _more),
                    ],
                  ),
                  Row(
                    children: [
                      _time(position),
                      Expanded(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            activeTrackColor: AppColors.accentMid,
                            inactiveTrackColor: Colors.white30,
                            thumbColor: Colors.white,
                            thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 7),
                          ),
                          child: Slider(
                            value: (position.inMilliseconds / maxMs)
                                .clamp(0.0, 1.0),
                            onChangeStart: (_) => _hideTimer?.cancel(),
                            onChangeEnd: (_) => _scheduleHide(),
                            onChanged: ready
                                ? (v) => c.seekTo(Duration(
                                    milliseconds: (maxMs * v).round()))
                                : null,
                          ),
                        ),
                      ),
                      _time(total),
                    ],
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(40),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _button(Icons.lock_open_rounded, 'Bloquear ecrã',
                              () => _locked = true),
                          _button(Icons.replay_10_rounded, 'Recuar 10 s',
                              ready ? () => _seekBy(-10) : null),
                          _button(
                              Icons.skip_previous_rounded,
                              'Vídeo anterior',
                              previous == null ? null : () => _open(previous),
                              size: 30),
                          const SizedBox(width: 4),
                          IconButton.filled(
                            tooltip: playing ? 'Pausar' : 'Reproduzir',
                            iconSize: 34,
                            style: IconButton.styleFrom(
                                backgroundColor: AppColors.accent),
                            color: Colors.white,
                            onPressed: ready ? () => _act(_togglePlay) : null,
                            icon: Icon(playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded),
                          ),
                          const SizedBox(width: 4),
                          _button(Icons.skip_next_rounded, 'Vídeo seguinte',
                              next == null ? null : () => _open(next),
                              size: 30),
                          _button(Icons.forward_10_rounded, 'Avançar 10 s',
                              ready ? () => _seekBy(10) : null),
                          _button(Icons.aspect_ratio_rounded, 'Proporção',
                              _chooseFit),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _time(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final hours = d.inHours > 0 ? '${d.inHours}:' : '';
    return Text(
      '$hours${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}',
      style: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    );
  }
}
