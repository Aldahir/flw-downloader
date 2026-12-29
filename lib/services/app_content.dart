import 'dart:async';

import 'package:flutter/foundation.dart';

import '../controllers/app_settings_controller.dart';
import 'api_service.dart';

/// Conteúdo gerido na administração: bónus, anúncios e notificações.
/// Sem ligação ao servidor a app continua a funcionar com o que já tinha.
class AppContent extends ChangeNotifier {
  AppContent._();

  static final AppContent instance = AppContent._();

  List<Map<String, dynamic>> adItems = const [];

  /// Bloco de banner do AdMob definido na administração; vazio = sem Google.
  String googleBanner = '';
  List<Map<String, dynamic>> notifications = const [];
  List<Map<String, dynamic>> questions = const [];
  bool askSecurityQuestions = false;
  int unread = 0;

  final List<Map<String, String>> _events = [];
  Timer? _flush;
  bool _reportedPreferences = false;

  Future<void> refresh() async {
    final settings = AppSettingsController.instance;
    if (!settings.isAuthenticated) return;
    final api = ApiService.instance;
    final results = await Future.wait([
      api.getJson('/api/app/config'),
      api.getJson('/api/app/ads'),
      api.getJson('/api/notifications'),
    ]);
    final [config, adData, feed] = results;
    if (config != null) {
      final reward = config['reward'];
      if (reward is Map) {
        AppSettingsController.rewardEnabled = reward['enabled'] == true;
        AppSettingsController.rewardGoal =
            (reward['goal'] as num?)?.toInt() ??
            AppSettingsController.rewardGoal;
        AppSettingsController.rewardAmountKz =
            (reward['amount_kz'] as num?)?.toInt() ??
            AppSettingsController.rewardAmountKz;
      }
      askSecurityQuestions = config['ask_security_questions'] == true;
      questions = [
        for (final q in (config['questions'] as List? ?? const []))
          if (q is Map) Map<String, dynamic>.from(q),
      ];
    }
    if (adData != null) googleBanner = '${adData['google']?['banner'] ?? ''}';
    if (adData?['items'] is List) {
      adItems = [
        for (final a in adData!['items'] as List)
          if (a is Map) Map<String, dynamic>.from(a),
      ];
    }
    if (feed != null) {
      notifications = [
        for (final n in (feed['items'] as List? ?? const []))
          if (n is Map) Map<String, dynamic>.from(n),
      ];
      unread = (feed['unread'] as num?)?.toInt() ?? 0;
    }
    if (!_reportedPreferences) {
      _reportedPreferences = true;
      track('theme', settings.themeMode.name);
      track('locale', settings.locale?.languageCode ?? 'sistema');
      track('audio_mode', settings.defaultAudio ? 'audio' : 'video');
    }
    notifyListeners();
  }

  Future<void> markRead() async {
    final ids = [
      for (final n in notifications)
        if (n['read'] != true) n['id'] as int,
    ];
    if (ids.isEmpty) return;
    final sent = await ApiService.instance.postJson('/api/notifications/read', {
      'ids': ids,
    });
    if (!sent) return;
    unread = 0;
    notifyListeners();
  }

  /// Contagens coletivas de utilização; seguem em lote, sem conteúdo pessoal.
  void track(String event, String value) {
    if (!AppSettingsController.instance.isAuthenticated) return;
    _events.add({'event': event, 'value': value});
    _flush ??= Timer(const Duration(seconds: 20), _send);
  }

  Future<void> _send() async {
    _flush = null;
    if (_events.isEmpty) return;
    final batch = _events.take(30).toList();
    _events.removeRange(0, batch.length);
    await ApiService.instance.postJson('/api/app/events', {'events': batch});
  }

  void clear() {
    _flush?.cancel();
    _flush = null;
    _events.clear();
    _reportedPreferences = false;
    adItems = const [];
    googleBanner = '';
    notifications = const [];
    unread = 0;
    notifyListeners();
  }
}
