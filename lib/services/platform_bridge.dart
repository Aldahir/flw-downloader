import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../controllers/app_settings_controller.dart';
import '../views/now_playing_audio_view.dart';
import '../views/now_playing_video_view.dart';
import '../views/playlists_view.dart';
import 'player_service.dart';

/// O que só o Android faz: widget, leitor flutuante, janela de vídeo,
/// notificações e ligações `flwdownloader://`. Noutros sistemas não faz nada.
class PlatformBridge {
  PlatformBridge._();
  static final PlatformBridge instance = PlatformBridge._();

  static const _channel = MethodChannel('flw/platform');

  final navigatorKey = GlobalKey<NavigatorState>();

  /// `true` enquanto a app é uma janela pequena sobre outras.
  final inPip = ValueNotifier<bool>(false);

  /// Separador pedido por uma ligação (índice da barra inferior).
  final tabRequest = ValueNotifier<int?>(null);

  bool _ready = false;
  String? _pending;
  String? _lastTitle;
  bool _lastPlaying = false;

  bool get supported => Platform.isAndroid;

  Future<T?> _call<T>(String method, [Object? arguments]) async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (_) {
      return null;
    } on MissingPluginException catch (_) {
      return null;
    }
  }

  void init() {
    if (!supported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'link') open('${call.arguments}');
      if (call.method == 'pip') inPip.value = call.arguments == true;
    });
    PlayerService.instance.addListener(_syncPlayer);
    unawaited(_call<String>('initialLink').then((link) {
      if (link != null) open(link);
    }));
  }

  void _syncPlayer() {
    final title = PlayerService.instance.current?.title;
    final playing = PlayerService.instance.isPlaying;
    if (title == _lastTitle && playing == _lastPlaying) return;
    _lastTitle = title;
    _lastPlaying = playing;
    _call<void>('updatePlayer', {'title': title, 'playing': playing});
  }

  /// O ecrã principal avisa quando já pode receber ligações.
  set ready(bool value) {
    _ready = value;
    final link = _pending;
    if (value && link != null) {
      _pending = null;
      open(link);
    }
  }

  /// `flwdownloader://player`, `://download/<id>`, `://progress`,
  /// `://downloads` e `://playlists`.
  void open(String link) {
    final uri = Uri.tryParse(link);
    if (uri == null || uri.scheme != 'flwdownloader') return;
    // O vídeo aberto já retoma sozinho quando a app volta.
    final video = NowPlayingVideoView.openItemId;
    if (uri.host == 'player' && video != null) return;
    final navigator = navigatorKey.currentState;
    if (!_ready ||
        navigator == null ||
        !AppSettingsController.instance.isAuthenticated) {
      _pending = link;
      return;
    }
    void push(Widget view) =>
        navigator.push(MaterialPageRoute(builder: (_) => view));
    void tab(int index) {
      navigator.popUntil((route) => route.isFirst);
      tabRequest.value = null;
      tabRequest.value = index;
    }

    switch (uri.host) {
      case 'player':
        final item = PlayerService.instance.current;
        if (item == null) return tab(2);
        navigator.popUntil((route) => route.isFirst);
        push(PlayerService.instance.showsVideo
            ? NowPlayingVideoView(item: item)
            : NowPlayingAudioView(item: item));
      case 'download':
        final id = uri.pathSegments.firstOrNull;
        final item = AppSettingsController.instance.downloads
            .where((e) => e.id == id)
            .firstOrNull;
        if (item == null) return tab(2);
        push(item.type.isAudio
            ? NowPlayingAudioView(item: item)
            : NowPlayingVideoView(item: item));
      case 'progress':
        tab(1);
      case 'downloads':
        tab(2);
      case 'playlists':
        push(const PlaylistsView());
    }
  }

  Future<({bool supported, bool allowed, bool enabled})> overlayState() async {
    final map = await _call<Map<Object?, Object?>>('overlayState');
    return (
      supported: map?['supported'] == true,
      allowed: map?['allowed'] == true,
      enabled: map?['enabled'] == true,
    );
  }

  Future<void> setOverlay(bool enabled) => _call<void>('setOverlay', enabled);

  Future<void> openOverlaySettings() => _call<void>('openOverlaySettings');

  /// Impede o ecrã de se apagar enquanto um vídeo toca.
  Future<void> keepScreenOn(bool on) => _call<void>('keepScreenOn', on);

  Future<bool> enterPip(Size video) async =>
      await _call<bool>('enterPip', {
        'width': video.width.round(),
        'height': video.height.round(),
      }) ??
      false;

  /// Pede ao telemóvel para juntar o widget; `false` se não o permitir.
  Future<bool> pinWidget() async => await _call<bool>('pinWidget') ?? false;

  Future<void> requestNotifications() => _call<void>('requestNotifications');

  /// Nome do telemóvel e arquiteturas que aceita, a preferida primeiro.
  Future<({String model, List<String> abis})?> deviceInfo() async {
    final map = await _call<Map<Object?, Object?>>('deviceInfo');
    if (map == null) return null;
    return (
      model: '${map['model'] ?? ''}',
      abis: [for (final abi in map['abis'] as List? ?? const []) '$abi'],
    );
  }

  /// Abre as definições de notificações da app; `false` se não houver.
  Future<bool> openNotificationSettings() async =>
      await _call<bool>('openNotificationSettings') ?? false;

  Future<void> notify({
    required String key,
    required String title,
    required String text,
    required String link,
  }) =>
      _call<void>('notify', {
        'id': key.hashCode & 0x7fffffff,
        'title': title,
        'text': text,
        'link': link,
      });

  /// Liga ou desliga o leitor flutuante, pedindo a autorização se faltar.
  Future<void> toggleOverlay(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final state = await overlayState();
    if (!state.supported) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Este telemóvel não permite o leitor flutuante.')));
      return;
    }
    if (state.enabled && state.allowed) {
      await setOverlay(false);
      messenger.showSnackBar(
          const SnackBar(content: Text('Leitor flutuante desligado.')));
      return;
    }
    await setOverlay(true);
    if (state.allowed) {
      messenger.showSnackBar(const SnackBar(
          content: Text(
              'Leitor flutuante ligado. Aparece quando saíres da app com algo a tocar.')));
    } else {
      messenger.showSnackBar(const SnackBar(
          content: Text(
              'Autoriza "Aparecer por cima de outras apps" para a FLW Downloader.')));
      await openOverlaySettings();
    }
  }
}
