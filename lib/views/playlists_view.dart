import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../models/media_models.dart';
import '../services/player_service.dart';
import '../services/playlist_store.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/mini_player.dart';
import 'now_playing_audio_view.dart';

/// Pede um nome para a lista; `null` se o utilizador desistir.
Future<String?> askPlaylistName(BuildContext context,
    {String initial = ''}) async {
  var name = initial;
  final result = await showDialog<String>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(initial.isEmpty ? 'Nova playlist' : 'Mudar o nome'),
      content: TextFormField(
        initialValue: initial,
        autofocus: true,
        maxLength: 60,
        decoration: const InputDecoration(hintText: 'Nome da playlist'),
        onChanged: (v) => name = v,
        onFieldSubmitted: (v) => Navigator.pop(dialog, v),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancelar')),
        FilledButton(
            onPressed: () => Navigator.pop(dialog, name),
            child: const Text('Guardar')),
      ],
    ),
  );
  return (result == null || result.trim().isEmpty) ? null : result.trim();
}

/// Folha para juntar um ficheiro a uma playlist existente ou nova.
Future<void> showAddToPlaylist(BuildContext context, MediaItem item) async {
  final store = PlaylistStore.instance;
  final messenger = ScaffoldMessenger.of(context);
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            leading: const Icon(Icons.add_rounded),
            title: const Text('Nova playlist'),
            onTap: () => Navigator.pop(sheet, ''),
          ),
          for (final list in store.playlists)
            ListTile(
              leading: const Icon(Icons.queue_music_rounded),
              title: Text(list.name),
              trailing: list.itemIds.contains(item.id)
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.pop(sheet, list.id),
            ),
        ],
      ),
    ),
  );
  if (choice == null) return;
  if (choice.isEmpty) {
    if (!context.mounted) return;
    final name = await askPlaylistName(context);
    if (name == null) return;
    await store.create(name, itemIds: [item.id]);
    messenger.showSnackBar(SnackBar(content: Text('Adicionado a "$name".')));
  } else {
    await store.add(choice, item.id);
    messenger.showSnackBar(SnackBar(
        content: Text('Adicionado a "${store.byId(choice)?.name}".')));
  }
}

class PlaylistsView extends StatelessWidget {
  const PlaylistsView({super.key});

  @override
  Widget build(BuildContext context) {
    final store = PlaylistStore.instance;
    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      bottomNavigationBar: const SafeArea(child: MiniPlayer()),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nova playlist'),
        onPressed: () async {
          final name = await askPlaylistName(context);
          if (name != null) await store.create(name);
        },
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const VidSnapAppBar(title: 'Playlists'),
            Expanded(
              child: ListenableBuilder(
                listenable: Listenable.merge(
                    [store, AppSettingsController.instance]),
                builder: (context, _) {
                  final lists = store.playlists;
                  if (lists.isEmpty) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(AppSpacing.xxl),
                        child: Text(
                          'Ainda não tens playlists. Cria uma e junta os teus ficheiros.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }
                  return ListView(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    children: [
                      for (final list in lists)
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.queue_music_rounded),
                            title: Text(list.name),
                            subtitle: Text('${list.items.length} ficheiro(s)'),
                            trailing: IconButton(
                              tooltip: 'Tocar',
                              icon: const Icon(Icons.play_circle_fill_rounded),
                              onPressed: list.items.isEmpty
                                  ? null
                                  : () => PlayerService.instance
                                      .playQueue(list.items),
                            ),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) =>
                                      PlaylistDetailView(id: list.id)),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PlaylistDetailView extends StatelessWidget {
  const PlaylistDetailView({super.key, required this.id});

  final String id;

  Future<void> _addFiles(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.75,
        child: ListenableBuilder(
          listenable: PlaylistStore.instance,
          builder: (context, _) {
            final ids = PlaylistStore.instance.byId(id)?.itemIds ?? const [];
            final all = AppSettingsController.instance.downloads;
            if (all.isEmpty) {
              return const Center(child: Text('Ainda não tens downloads.'));
            }
            return ListView.builder(
              itemCount: all.length,
              itemBuilder: (context, i) => CheckboxListTile(
                value: ids.contains(all[i].id),
                title: Text(all[i].title,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(all[i].summaryMeta),
                onChanged: (on) => on == true
                    ? PlaylistStore.instance.add(id, all[i].id)
                    : PlaylistStore.instance.remove(id, all[i].id),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = PlaylistStore.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([store, AppSettingsController.instance]),
      builder: (context, _) {
        final list = store.byId(id);
        if (list == null) return const Scaffold();
        final items = list.items;
        return Scaffold(
          backgroundColor: AppColors.bgOf(context),
          appBar: AppBar(
            title: Text(list.name),
            actions: [
              IconButton(
                tooltip: 'Mudar o nome',
                icon: const Icon(Icons.edit_rounded),
                onPressed: () async {
                  final name =
                      await askPlaylistName(context, initial: list.name);
                  if (name != null) await store.rename(id, name);
                },
              ),
              IconButton(
                tooltip: 'Apagar playlist',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () async {
                  final navigator = Navigator.of(context);
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (dialog) => AlertDialog(
                      title: const Text('Apagar playlist?'),
                      content: const Text(
                          'Os ficheiros continuam nos teus downloads.'),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(dialog, false),
                            child: const Text('Cancelar')),
                        FilledButton(
                            onPressed: () => Navigator.pop(dialog, true),
                            child: const Text('Apagar')),
                      ],
                    ),
                  );
                  if (ok != true) return;
                  navigator.pop();
                  await store.delete(id);
                },
              ),
            ],
          ),
          bottomNavigationBar: const SafeArea(child: MiniPlayer()),
          floatingActionButton: FloatingActionButton.extended(
            icon: const Icon(Icons.playlist_add_rounded),
            label: const Text('Adicionar'),
            onPressed: () => _addFiles(context),
          ),
          body: items.isEmpty
              ? const Center(child: Text('Esta playlist está vazia.'))
              : ReorderableListView.builder(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: items.length,
                  onReorderItem: (from, to) {
                    final ids = [for (final item in items) item.id];
                    ids.insert(to, ids.removeAt(from));
                    store.reorder(id, ids);
                  },
                  itemBuilder: (context, i) => ListTile(
                    key: ValueKey(items[i].id),
                    leading: Icon(items[i].type.isAudio
                        ? Icons.music_note_rounded
                        : Icons.movie_rounded),
                    title: Text(items[i].title,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(items[i].summaryMeta),
                    trailing: IconButton(
                      tooltip: 'Retirar da playlist',
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                      onPressed: () => store.remove(id, items[i].id),
                    ),
                    onTap: () async {
                      final navigator = Navigator.of(context);
                      await PlayerService.instance
                          .playQueue(items, index: i);
                      navigator.push(MaterialPageRoute(
                          builder: (_) =>
                              NowPlayingAudioView(item: items[i])));
                    },
                  ),
                ),
        );
      },
    );
  }
}
