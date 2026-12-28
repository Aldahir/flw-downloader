import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart' as bg;
import '../controllers/app_settings_controller.dart';
import '../models/media_models.dart';
import 'api_service.dart';

/// Leitor único da app. Continua a tocar ao mudar de ecrã ou fechar a app e
/// mostra os controlos na notificação e no ecrã de bloqueio.
///
/// Os vídeos também podem entrar na fila: aqui toca-se só o som.
class PlayerService extends ChangeNotifier {
  PlayerService._() {
    player.currentIndexStream.listen((_) => notifyListeners());
    player.playerStateStream.listen((_) => notifyListeners());
    player.shuffleModeEnabledStream.listen((_) => notifyListeners());
    player.loopModeStream.listen((_) => notifyListeners());
    player.speedStream.listen((_) => notifyListeners());
    AppSettingsController.instance.addListener(_onSettingsChanged);
  }

  static final PlayerService instance = PlayerService._();

  /// Tem de correr antes de `runApp` e antes de criar qualquer leitor.
  static Future<void> init() => bg.JustAudioBackground.init(
        androidNotificationChannelId: 'com.aldair.flw_downloader.player',
        androidNotificationChannelName: 'Leitor',
        androidNotificationOngoing: true,
      );

  final AudioPlayer player = AudioPlayer();
  List<MediaItem> _queue = const [];
  String? error;
  Timer? _sleepTimer;
  DateTime? sleepAt;

  List<MediaItem> get queue => _queue;

  MediaItem? get current {
    final i = player.currentIndex;
    return i == null || i >= _queue.length ? null : _queue[i];
  }

  /// Um vídeo sozinho no leitor volta a abrir-se como vídeo.
  bool get showsVideo =>
      _queue.length == 1 && current != null && !current!.type.isAudio;

  bool get isPlaying =>
      player.playing && player.processingState != ProcessingState.completed;

  Future<AudioSource> _source(MediaItem item) async {
    final tag = bg.MediaItem(
      id: item.id,
      title: item.title,
      artist: item.platform.label,
      duration: item.duration > Duration.zero ? item.duration : null,
    );
    final path = item.localPath;
    if (path != null && path.isNotEmpty && await File(path).exists()) {
      return AudioSource.file(path, tag: tag);
    }
    return AudioSource.uri(
      Uri.parse(ApiService.instance.fileUrlForJob(item.id)),
      headers: ApiService.instance.authHeaders,
      tag: tag,
    );
  }

  /// Toca `items` a partir de `index`.
  Future<void> playQueue(
    List<MediaItem> items, {
    int index = 0,
    Duration position = Duration.zero,
  }) async {
    if (items.isEmpty) return;
    error = null;
    final start = index.clamp(0, items.length - 1);
    try {
      final sources = [for (final item in items) await _source(item)];
      _queue = List.unmodifiable(items);
      await player.setAudioSources(sources,
          initialIndex: start, initialPosition: position);
      notifyListeners();
      unawaited(player.play());
    } catch (_) {
      error =
          'Não foi possível reproduzir. Verifica o ficheiro ou a ligação ao servidor.';
      notifyListeners();
    }
  }

  /// Se o item já está na fila salta para ele, sem recomeçar o que já toca.
  Future<void> playItem(MediaItem item, {List<MediaItem>? within}) async {
    if (current?.id == item.id) {
      if (!player.playing) unawaited(player.play());
      return;
    }
    final list = within ?? [item];
    final index = list.indexWhere((e) => e.id == item.id);
    await playQueue(index < 0 ? [item] : list, index: index < 0 ? 0 : index);
  }

  Future<void> toggle() async {
    if (isPlaying) {
      await player.pause();
    } else {
      if (player.processingState == ProcessingState.completed) {
        await player.seek(Duration.zero, index: player.effectiveIndices.first);
      }
      unawaited(player.play());
    }
  }

  Future<void> seekBy(Duration delta) async {
    var target = player.position + delta;
    final total = player.duration ?? Duration.zero;
    if (target < Duration.zero) target = Duration.zero;
    if (total > Duration.zero && target > total) target = total;
    await player.seek(target);
  }

  Future<void> toggleShuffle() async {
    final enable = !player.shuffleModeEnabled;
    if (enable) await player.shuffle();
    await player.setShuffleModeEnabled(enable);
  }

  Future<void> cycleRepeat() => player.setLoopMode(switch (player.loopMode) {
        LoopMode.off => LoopMode.all,
        LoopMode.all => LoopMode.one,
        LoopMode.one => LoopMode.off,
      });

  /// Pausa daqui a `after`; `null` desliga o temporizador.
  void setSleepTimer(Duration? after) {
    _sleepTimer?.cancel();
    sleepAt = after == null ? null : DateTime.now().add(after);
    if (after != null) {
      _sleepTimer = Timer(after, () {
        sleepAt = null;
        player.pause();
        notifyListeners();
      });
    }
    notifyListeners();
  }

  Future<void> stop() async {
    setSleepTimer(null);
    _queue = const [];
    await player.stop();
    await player.clearAudioSources();
    notifyListeners();
  }

  /// Sair da conta ou apagar um ficheiro tira-o do leitor.
  void _onSettingsChanged() {
    final settings = AppSettingsController.instance;
    if (_queue.isEmpty) return;
    if (!settings.isAuthenticated) {
      stop();
      return;
    }
    final gone = [
      for (var i = _queue.length - 1; i >= 0; i--)
        if (!settings.isDownloaded(_queue[i].id)) i
    ];
    if (gone.isEmpty) return;
    if (gone.length == _queue.length) {
      stop();
      return;
    }
    final left = [..._queue];
    for (final i in gone) {
      left.removeAt(i);
      player.removeAudioSourceAt(i);
    }
    _queue = List.unmodifiable(left);
    notifyListeners();
  }
}
