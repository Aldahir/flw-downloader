import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/media_models.dart';

/// App-wide reactive state for theme, locale, auth state, apiKey,
/// persisted downloads/active tasks (no sample data), manual transcription rewards,
/// and media actions.
class AppSettingsController extends ChangeNotifier {
  AppSettingsController._();

  static final AppSettingsController instance = AppSettingsController._();

  static const _kThemeMode = 'flw_theme_mode';
  static const _kLocaleCode = 'flw_locale_code';
  static const _kIsLoggedIn = 'flw_is_logged_in';
  static const _kUserName = 'flw_user_name';
  static const _kUserEmail = 'flw_user_email';
  static const _kUserPhone = 'flw_user_phone';
  static const _kTranscribedIds = 'flw_transcribed_ids';
  static const _kRewardClaimed = 'flw_reward_claimed';
  static const _kApiBaseUrl = 'flw_api_base_url';
  static const _kApiKey = 'flw_api_key';
  static const _kTokenId = 'flw_token_id';
  static const _kTokenExpiresAt = 'flw_token_expires_at';
  static const _kDownloadsJson = 'flw_downloads_json';
  static const _kActiveTasksJson = 'flw_active_tasks_json';
  static const _kLocalComponentsPromptSeen = 'flw_local_components_prompt_seen';
  static const _kFfmpegInstalled = 'flw_ffmpeg_installed';
  static const _kWhisperInstalled = 'flw_whisper_installed';
  static const _kUserId = 'flw_user_id';
  static const _kDefaultAudio = 'flw_default_audio';
  static const _kLikedIds = 'flw_liked_ids';
  static const _kWatchLaterIds = 'flw_watch_later_ids';
  static const _kTranscriptions = 'flw_transcriptions';
  static const _kHiddenIds = 'flw_hidden_ids';

  // Definidos na administração; estes valem enquanto o servidor não responde.
  static int rewardGoal = 10;
  static int rewardAmountKz = 2000;
  static bool rewardEnabled = true;

  static String get rewardText {
    final digits = '$rewardAmountKz';
    final head = digits.length > 3 ? digits.substring(0, digits.length - 3) : '';
    return head.isEmpty
        ? '$digits Kz'
        : '$head ${digits.substring(digits.length - 3)} Kz';
  }
  /// Servidor publicado. Em desenvolvimento pode trocar-se com
  /// `--dart-define=API_URL=http://…` ou no ecrã de entrada.
  static const String defaultApiBaseUrl = String.fromEnvironment('API_URL',
      defaultValue: 'https://api.twoceansmining.ao');

  ThemeMode _themeMode = ThemeMode.system;
  Locale? _locale;
  bool _isLoggedIn = false;
  String _userId = '';
  bool _defaultAudio = false;
  String _userName = '';
  String _userEmail = '';
  String _userPhone = '';
  bool _rewardClaimed = false;
  String _apiBaseUrl = defaultApiBaseUrl;
  String _apiKey = '';
  String _tokenId = '';
  String _tokenExpiresAt = '';
  bool _localComponentsPromptSeen = false;
  bool _ffmpegInstalled = false;
  bool _whisperInstalled = false;

  final List<MediaItem> _downloads = [];
  final List<DownloadTask> _activeTasks = [];
  final Set<String> _likedIds = {};
  final Set<String> _watchLaterIds = {};
  final Set<String> _transcribedIds = {};
  final Map<String, String> _transcriptions = {};
  final Set<String> _hiddenIds = {};

  ThemeMode get themeMode => _themeMode;
  Locale? get locale => _locale;
  bool get isLoggedIn => _isLoggedIn;
  String get userId => _userId;
  bool get defaultAudio => _defaultAudio;
  bool isHidden(String id) => _hiddenIds.contains(id);
  String get userName => _userName;
  String get userEmail => _userEmail;
  String get userPhone => _userPhone;
  bool get rewardClaimed => _rewardClaimed;
  String get apiBaseUrl => _apiBaseUrl;
  String get apiKey => _apiKey;
  String get tokenId => _tokenId;
  String get tokenExpiresAt => _tokenExpiresAt;
  bool get hasApiKey => _apiKey.isNotEmpty;
  bool get isAuthenticated =>
      _isLoggedIn && _apiKey.isNotEmpty && _userId.isNotEmpty;

  /// Chave de armazenamento exclusiva do utilizador com sessão iniciada.
  String _scoped(String key) => '$key.$_userId';
  bool get localComponentsPromptSeen => _localComponentsPromptSeen;
  bool get ffmpegInstalled => _ffmpegInstalled;
  bool get whisperInstalled => _whisperInstalled;
  bool get allLocalComponentsInstalled =>
      _ffmpegInstalled && _whisperInstalled;
  bool get shouldAutoPromptLocalComponents =>
      !_localComponentsPromptSeen && !allLocalComponentsInstalled;
  int get installedLocalComponentsCount =>
      (_ffmpegInstalled ? 1 : 0) + (_whisperInstalled ? 1 : 0);

  List<MediaItem> get downloads => List.unmodifiable(_downloads);
  List<DownloadTask> get activeTasks => List.unmodifiable(_activeTasks);
  double get totalStorageMb =>
      _downloads.fold<double>(0.0, (acc, item) => acc + item.sizeMb);
  Set<String> get likedIds => Set.unmodifiable(_likedIds);
  Set<String> get watchLaterIds => Set.unmodifiable(_watchLaterIds);
  Set<String> get transcribedIds => Set.unmodifiable(_transcribedIds);
  int get transcribedCount => _transcribedIds.length;
  bool get canClaimReward =>
      rewardEnabled &&
      _transcribedIds.length >= rewardGoal &&
      !_rewardClaimed;

  bool isDownloaded(String id) => _downloads.any((e) => e.id == id);
  bool isLiked(String id) => _likedIds.contains(id);
  bool isSavedForLater(String id) => _watchLaterIds.contains(id);
  bool isTranscribed(String id) => _transcribedIds.contains(id);
  String transcriptionFor(String id) => _transcriptions[id] ?? '';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTheme = prefs.getString(_kThemeMode);
    _themeMode = switch (savedTheme) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };

    final savedLocale = prefs.getString(_kLocaleCode);
    if (savedLocale != null && savedLocale.isNotEmpty) {
      _locale = Locale(savedLocale);
    }

    _isLoggedIn = prefs.getBool(_kIsLoggedIn) ?? false;
    _userName = prefs.getString(_kUserName) ?? '';
    _userEmail = prefs.getString(_kUserEmail) ?? '';
    _userPhone = prefs.getString(_kUserPhone) ?? '';
    _userId = prefs.getString(_kUserId) ?? '';
    _defaultAudio = prefs.getBool(_kDefaultAudio) ?? false;
    // A versão publicada usa sempre o servidor com que foi gerada: um endereço
    // local guardado de testes anteriores deixa de contar.
    _apiBaseUrl = kReleaseMode
        ? defaultApiBaseUrl
        : prefs.getString(_kApiBaseUrl) ?? defaultApiBaseUrl;
    _apiKey = prefs.getString(_kApiKey) ?? '';
    _tokenId = prefs.getString(_kTokenId) ?? '';
    _tokenExpiresAt = prefs.getString(_kTokenExpiresAt) ?? '';
    _localComponentsPromptSeen =
        prefs.getBool(_kLocalComponentsPromptSeen) ?? false;
    _ffmpegInstalled = prefs.getBool(_kFfmpegInstalled) ?? false;
    _whisperInstalled = prefs.getBool(_kWhisperInstalled) ?? false;

    await _loadUserData(prefs);
    notifyListeners();
  }

  void _clearUserData() {
    _downloads.clear();
    _activeTasks.clear();
    _likedIds.clear();
    _watchLaterIds.clear();
    _transcribedIds.clear();
    _transcriptions.clear();
    _hiddenIds.clear();
    _rewardClaimed = false;
  }

  Future<void> _loadUserData(SharedPreferences prefs) async {
    _clearUserData();
    if (_userId.isEmpty) return;

    Set<String> readSet(String key) =>
        (prefs.getStringList(_scoped(key)) ?? const []).toSet();
    _likedIds.addAll(readSet(_kLikedIds));
    _watchLaterIds.addAll(readSet(_kWatchLaterIds));
    _transcribedIds.addAll(readSet(_kTranscribedIds));
    _hiddenIds.addAll(readSet(_kHiddenIds));
    _rewardClaimed = prefs.getBool(_scoped(_kRewardClaimed)) ?? false;

    List<Map<String, dynamic>> readList(String key) {
      try {
        final decoded = jsonDecode(prefs.getString(_scoped(key)) ?? '[]');
        return (decoded as List).whereType<Map<String, dynamic>>().toList();
      } catch (_) {
        return const [];
      }
    }

    try {
      final raw = jsonDecode(prefs.getString(_scoped(_kTranscriptions)) ?? '{}');
      (raw as Map).forEach((k, v) => _transcriptions['$k'] = '$v');
    } catch (_) {}

    // No iOS a pasta da app muda entre instalações: refaz o caminho.
    String docs = '';
    try {
      docs = (await getApplicationDocumentsDirectory()).path;
    } catch (_) {}
    for (final entry in readList(_kDownloadsJson)) {
      final path = entry['localPath']?.toString();
      final cut = path?.indexOf('/FlowDownloader/') ?? -1;
      if (cut >= 0 && docs.isNotEmpty) {
        entry['localPath'] = '$docs${path!.substring(cut)}';
      }
      _downloads.add(MediaItem.fromJson(entry));
    }
    _activeTasks.addAll(readList(_kActiveTasksJson).map(DownloadTask.fromJson));
  }

  Future<void> _persistDownloads() => _persistList(
        _kDownloadsJson,
        _downloads.map((e) => e.toJson()).toList(),
      );

  Future<void> _persistActiveTasks() => _persistList(
        _kActiveTasksJson,
        _activeTasks.map((e) => e.toJson()).toList(),
      );

  Future<void> _persistList(String key, List<Object> values) async {
    if (_userId.isEmpty) return;
    final storageKey = _scoped(key);
    final encoded = jsonEncode(values);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, encoded);
  }

  Future<void> _persistSet(String key, Set<String> values) async {
    if (_userId.isEmpty) return;
    final storageKey = _scoped(key);
    final copy = values.toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(storageKey, copy);
  }

  Future<void> addDownload(MediaItem item) async {
    _downloads.removeWhere((e) => e.id == item.id);
    _downloads.insert(0, item);
    notifyListeners();
    await _persistDownloads();
  }

  Future<void> addActiveTask(DownloadTask task) async {
    _activeTasks.removeWhere((t) => t.id == task.id);
    _activeTasks.insert(0, task);
    notifyListeners();
    await _persistActiveTasks();
  }

  Future<void> updateActiveTask(DownloadTask updated) async {
    final idx = _activeTasks.indexWhere((t) => t.id == updated.id);
    if (idx == -1) return;
    _activeTasks[idx] = updated;
    notifyListeners();
    await _persistActiveTasks();
  }

  Future<void> removeActiveTask(String id) async {
    _activeTasks.removeWhere((t) => t.id == id);
    notifyListeners();
    await _persistActiveTasks();
  }

  Future<void> completeActiveTask(String id, MediaItem item) async {
    _activeTasks.removeWhere((t) => t.id == id);
    _downloads.removeWhere((e) => e.id == item.id);
    _downloads.insert(0, item);
    notifyListeners();
    await _persistActiveTasks();
    await _persistDownloads();
  }

  Future<void> deleteDownload(String id) async {
    final idx = _downloads.indexWhere((item) => item.id == id);
    if (idx != -1) {
      final localPath = _downloads[idx].localPath;
      if (localPath != null && localPath.isNotEmpty) {
        try {
          final f = File(localPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
      _downloads.removeAt(idx);
    }
    _hiddenIds.add(id);
    _likedIds.remove(id);
    _watchLaterIds.remove(id);
    _transcriptions.remove(id);
    notifyListeners();
    await _persistDownloads();
    await _persistSet(_kHiddenIds, _hiddenIds);
    await _persistSet(_kLikedIds, _likedIds);
    await _persistSet(_kWatchLaterIds, _watchLaterIds);
  }

  Future<void> setDefaultAudio(bool value) async {
    _defaultAudio = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kDefaultAudio, value);
  }

  Future<void> setApiBaseUrl(String url) async {
    final cleaned = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleaned.isEmpty) return;
    _apiBaseUrl = cleaned;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kApiBaseUrl, _apiBaseUrl);
  }

  Future<void> setApiKey(
    String key, {
    String? tokenId,
    String? expiresAt,
  }) async {
    _apiKey = key.trim();
    if (tokenId != null) _tokenId = tokenId.trim();
    if (expiresAt != null) _tokenExpiresAt = expiresAt.trim();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (_apiKey.isEmpty) {
      await prefs.remove(_kApiKey);
      await prefs.remove(_kTokenId);
      await prefs.remove(_kTokenExpiresAt);
    } else {
      await prefs.setString(_kApiKey, _apiKey);
      await prefs.setString(_kTokenId, _tokenId);
      await prefs.setString(_kTokenExpiresAt, _tokenExpiresAt);
    }
  }

  Future<void> clearApiKey() => setApiKey('', tokenId: '', expiresAt: '');

  Future<void> markLocalComponentsPromptSeen() async {
    _localComponentsPromptSeen = true;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kLocalComponentsPromptSeen, true);
  }

  Future<void> setFfmpegInstalled(bool value) async {
    _ffmpegInstalled = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kFfmpegInstalled, value);
  }

  Future<void> setWhisperInstalled(bool value) async {
    _whisperInstalled = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kWhisperInstalled, value);
  }

  Future<void> saveManualTranscription({
    required String itemId,
    required String text,
  }) async {
    if (_userId.isEmpty) return;
    _transcriptions[itemId] = text.trim();
    if (text.trim().isNotEmpty) _transcribedIds.add(itemId);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _scoped(_kTranscriptions),
      jsonEncode(_transcriptions),
    );
    await _persistSet(_kTranscribedIds, _transcribedIds);
  }

  Future<void> claimReward() async {
    if (!canClaimReward || _userId.isEmpty) return;
    _rewardClaimed = true;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_scoped(_kRewardClaimed), true);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kThemeMode, switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    });
  }

  Future<void> setLocale(Locale? locale) async {
    _locale = locale;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (locale == null) {
      await prefs.remove(_kLocaleCode);
    } else {
      await prefs.setString(_kLocaleCode, locale.languageCode);
    }
  }

  void toggleLike(String id) {
    if (!_likedIds.add(id)) _likedIds.remove(id);
    notifyListeners();
    _persistSet(_kLikedIds, _likedIds);
  }

  void toggleWatchLater(String id) {
    if (!_watchLaterIds.add(id)) _watchLaterIds.remove(id);
    notifyListeners();
    _persistSet(_kWatchLaterIds, _watchLaterIds);
  }

  Future<void> signIn({
    required String userId,
    required String email,
    required String apiKey,
    String? name,
    String? tokenId,
    String? tokenExpiresAt,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    _userId = userId;
    _userEmail = email.trim();
    _userName = (name != null && name.trim().isNotEmpty)
        ? name.trim()
        : email.split('@').first;
    _userPhone = '';
    _apiKey = apiKey.trim();
    _tokenId = (tokenId ?? '').trim();
    _tokenExpiresAt = (tokenExpiresAt ?? '').trim();
    await _loadUserData(prefs);
    await prefs.setString(_kUserId, _userId);
    await prefs.setString(_kUserName, _userName);
    await prefs.setString(_kUserEmail, _userEmail);
    await prefs.setString(_kApiKey, _apiKey);
    await prefs.setString(_kTokenId, _tokenId);
    await prefs.setString(_kTokenExpiresAt, _tokenExpiresAt);
    await prefs.setBool(_kIsLoggedIn, true);
    _isLoggedIn = true;
    notifyListeners();
  }

  Future<void> updateProfile({
    required String name,
    required String email,
  }) async {
    _userName = name.trim();
    _userEmail = email.trim();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUserName, _userName);
    await prefs.setString(_kUserEmail, _userEmail);
  }

  /// Termina a sessão. Os dados ficam guardados só para este utilizador.
  Future<void> signOut() async {
    _isLoggedIn = false;
    _userId = '';
    _userName = '';
    _userEmail = '';
    _userPhone = '';
    _apiKey = '';
    _tokenId = '';
    _tokenExpiresAt = '';
    _clearUserData();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kIsLoggedIn, false);
    for (final key in [
      _kUserId,
      _kUserName,
      _kUserEmail,
      _kUserPhone,
      _kApiKey,
      _kTokenId,
      _kTokenExpiresAt,
    ]) {
      await prefs.remove(key);
    }
  }

  /// Apaga do telemóvel tudo o que pertence à conta atual.
  Future<void> deleteAccount() async {
    for (final item in List.of(_downloads)) {
      final localPath = item.localPath;
      if (localPath != null && localPath.isNotEmpty) {
        try {
          final f = File(localPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
    if (_userId.isNotEmpty) {
      final prefs = await SharedPreferences.getInstance();
      for (final key in [
        _kDownloadsJson,
        _kActiveTasksJson,
        _kLikedIds,
        _kWatchLaterIds,
        _kTranscribedIds,
        _kTranscriptions,
        _kHiddenIds,
        _kRewardClaimed,
      ]) {
        await prefs.remove(_scoped(key));
      }
    }
    await signOut();
  }
}
