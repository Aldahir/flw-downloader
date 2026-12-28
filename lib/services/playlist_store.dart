import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../controllers/app_settings_controller.dart';
import '../models/media_models.dart';

class Playlist {
  const Playlist({required this.id, required this.name, required this.itemIds});

  final String id;
  final String name;
  final List<String> itemIds;

  /// Os itens que ainda existem na biblioteca, pela ordem da lista.
  List<MediaItem> get items {
    final byId = {
      for (final item in AppSettingsController.instance.downloads) item.id: item
    };
    return [
      for (final id in itemIds)
        if (byId[id] != null) byId[id]!
    ];
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'items': itemIds};

  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
        id: '${j['id']}',
        name: '${j['name']}',
        itemIds: [for (final e in (j['items'] as List? ?? const [])) '$e'],
      );
}

/// Listas de reprodução guardadas no telemóvel, separadas por conta.
class PlaylistStore extends ChangeNotifier {
  PlaylistStore._() {
    AppSettingsController.instance.addListener(_syncUser);
    _syncUser();
  }

  static final PlaylistStore instance = PlaylistStore._();

  String _user = '';
  List<Playlist> _lists = [];

  List<Playlist> get playlists => List.unmodifiable(_lists);

  String get _key => 'flw_playlists_$_user';

  Playlist? byId(String id) {
    for (final list in _lists) {
      if (list.id == id) return list;
    }
    return null;
  }

  Future<void> _syncUser() async {
    final settings = AppSettingsController.instance;
    final user = settings.isAuthenticated ? settings.userId : '';
    if (user == _user) return;
    _user = user;
    _lists = [];
    notifyListeners();
    if (user.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    if (user != _user) return;
    try {
      final raw = jsonDecode(prefs.getString(_key) ?? '[]') as List;
      _lists = [
        for (final e in raw.whereType<Map<String, dynamic>>())
          Playlist.fromJson(e)
      ];
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _save() async {
    notifyListeners();
    if (_user.isEmpty) return;
    final key = _key;
    final data = jsonEncode([for (final list in _lists) list.toJson()]);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, data);
  }

  Future<Playlist> create(String name, {List<String> itemIds = const []}) async {
    final list = Playlist(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim(),
      itemIds: List.of(itemIds),
    );
    _lists = [..._lists, list];
    await _save();
    return list;
  }

  Future<void> _replace(
      String id, Playlist Function(Playlist current) change) async {
    _lists = [for (final l in _lists) l.id == id ? change(l) : l];
    await _save();
  }

  Future<void> rename(String id, String name) => _replace(
      id, (l) => Playlist(id: id, name: name.trim(), itemIds: l.itemIds));

  Future<void> add(String id, String itemId) => _replace(
      id,
      (l) => l.itemIds.contains(itemId)
          ? l
          : Playlist(id: id, name: l.name, itemIds: [...l.itemIds, itemId]));

  Future<void> remove(String id, String itemId) => _replace(
      id,
      (l) => Playlist(
          id: id,
          name: l.name,
          itemIds: l.itemIds.where((e) => e != itemId).toList()));

  Future<void> reorder(String id, List<String> itemIds) =>
      _replace(id, (l) => Playlist(id: id, name: l.name, itemIds: itemIds));

  Future<void> delete(String id) async {
    _lists = _lists.where((l) => l.id != id).toList();
    await _save();
  }
}
