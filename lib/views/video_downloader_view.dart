import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/app_settings_controller.dart';
import '../models/media_models.dart';
import '../services/api_service.dart';
import '../services/download_manager.dart';
import '../widgets/download_progress_card.dart';
import 'now_playing_audio_view.dart';
import 'now_playing_video_view.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/gradient_button.dart';
import '../widgets/media_thumbnail.dart';
import '../widgets/platform_badge.dart';
import '../widgets/quality_option_tile.dart';

/// Video & MP3 Downloader screen wired exclusively to the live API (port 1066)
/// and persisted device downloads via [AppSettingsController].
class VideoDownloaderView extends StatefulWidget {
  const VideoDownloaderView({
    super.key,
    this.initialPlatform = PlatformType.facebook,
    this.isAudioMode = false,
    this.initialUrl,
    this.initialInfo,
  });

  final PlatformType initialPlatform;
  final bool isAudioMode;
  final String? initialUrl;
  final Map<String, dynamic>? initialInfo;

  @override
  State<VideoDownloaderView> createState() => _VideoDownloaderViewState();
}

class _VideoDownloaderViewState extends State<VideoDownloaderView> {
  static const List<QualityOption> _defaultAudioFormats = [
    QualityOption(
      resolution: 'MP3',
      label: 'Melhor áudio',
      format: 'MP3',
      sizeMb: 0,
      isBest: true,
      formatId: 'bestaudio/best',
    ),
  ];

  static const List<QualityOption> _defaultVideoFormats = [
    QualityOption(
      resolution: 'Auto',
      label: 'Melhor qualidade',
      format: 'MP4',
      sizeMb: 0,
      isBest: true,
      formatId: 'bestvideo+bestaudio/best',
    ),
  ];

  late PlatformType _selectedPlatform;
  late TextEditingController _urlController;
  int _selectedQualityIndex = 0;

  bool _fetching = false;
  bool _downloading = false;
  String? _jobId;
  /// Link do download em curso; o cartão de progresso substitui o da pré-visualização.
  String? _jobUrl;
  String? _infoUrl;
  String? _mediaTitle;
  String? _mediaDuration;
  String? _mediaPlatformLabel;
  List<QualityOption>? _apiQualities;

  /// Vídeos da playlist do link; `null` quando o link é de um só vídeo.
  List<({String url, String title})>? _entries;
  final _selected = <int>{};
  /// Vídeo ou áudio; começa na preferência, mas muda-se neste ecrã.
  late bool _audio = widget.isAudioMode;
  Map<String, dynamic>? _info;
  int? _playlistHeight;

  void _setAudio(bool audio) {
    setState(() {
      _audio = audio;
      _apiQualities = null;
      _selectedQualityIndex = 0;
    });
    if (_info != null) _applyInfo(_info!);
  }

  List<QualityOption> get _qualities {
    if (_apiQualities != null && _apiQualities!.isNotEmpty) {
      return _apiQualities!;
    }
    return _audio ? _defaultAudioFormats : _defaultVideoFormats;
  }

  @override
  void initState() {
    super.initState();
    _selectedPlatform = widget.initialPlatform;
    _urlController = TextEditingController(text: widget.initialUrl ?? '');
    _urlController.addListener(_onUrlChanged);
    AppSettingsController.instance.addListener(_onDownloadsChanged);
    if (widget.initialInfo != null) {
      _infoUrl = _urlController.text.trim();
      _applyInfo(widget.initialInfo!);
    }
  }

  @override
  void dispose() {
    AppSettingsController.instance.removeListener(_onDownloadsChanged);
    _urlController.dispose();
    super.dispose();
  }

  /// Outro link: a informação e as qualidades anteriores já não servem.
  void _onUrlChanged() {
    if (_infoUrl == null || _urlController.text.trim() == _infoUrl) return;
    _info = null;
    setState(() {
      _infoUrl = null;
      _mediaTitle = null;
      _mediaDuration = null;
      _apiQualities = null;
      _entries = null;
      _selected.clear();
      _selectedQualityIndex = 0;
    });
  }

  /// Deixa o ecrã como novo, sem campo focado.
  void _reset() {
    FocusManager.instance.primaryFocus?.unfocus();
    _jobId = null;
    _jobUrl = null;
    _info = null;
    _infoUrl = null;
    _urlController.clear();
    setState(() {
      _mediaTitle = null;
      _mediaDuration = null;
      _mediaPlatformLabel = null;
      _apiQualities = null;
      _entries = null;
      _selected.clear();
      _selectedQualityIndex = 0;
      _playlistHeight = null;
      _selectedPlatform = widget.initialPlatform;
      _audio = widget.isAudioMode;
    });
  }

  /// O download pedido aqui chegou ao telemóvel: limpa o formulário.
  void _onDownloadsChanged() {
    final jobId = _jobId;
    if (jobId == null || !mounted) return;
    final item = AppSettingsController.instance.downloads
        .where((e) => e.id == jobId)
        .firstOrNull;
    if (item == null) return;
    // Se entretanto já se está a preparar outro link, esse fica.
    if (_urlController.text.trim() == _jobUrl) {
      _reset();
    } else {
      setState(() => _jobId = _jobUrl = null);
    }
    final navigator = Navigator.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: const Text('Download concluído.'),
        action: SnackBarAction(
          label: 'Abrir',
          onPressed: () => navigator.push(
            MaterialPageRoute(
              builder: (_) => item.type.isAudio
                  ? NowPlayingAudioView(item: item)
                  : NowPlayingVideoView(item: item),
            ),
          ),
        ),
      ),
    );
  }

  /// `true` enquanto o link do campo está a ser descarregado.
  bool get _jobIsCurrent =>
      _jobId != null &&
      _urlController.text.trim() == _jobUrl &&
      AppSettingsController.instance.activeTasks.any((t) => t.id == _jobId);

  /// Progresso do download pedido neste ecrã.
  Widget _buildCurrentJob() {
    final task = AppSettingsController.instance.activeTasks
        .where((t) => t.id == _jobId)
        .firstOrNull;
    if (task == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: DownloadProgressCard(
        task: task,
        onRetry: () => _retry(task),
        onCancel: () => DownloadManager.instance.cancel(task.id),
      ),
    );
  }

  Future<void> _retry(DownloadTask task) async {
    final message = await DownloadManager.instance.retry(task);
    if (!mounted) return;
    // Um novo pedido tem outro id: o cartão passa a segui-lo.
    final tasks = AppSettingsController.instance.activeTasks;
    if (!tasks.any((t) => t.id == task.id)) {
      final next = tasks.where((t) => t.sourceUrl == task.sourceUrl).firstOrNull;
      if (next != null) setState(() => _jobId = next.id);
    }
    _notify(message);
  }

  void _notify(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
    );
  }

  void _applyPlaylist(Map<String, dynamic> info) {
    final entries = <({String url, String title})>[];
    for (final e in (info['entries'] as List? ?? const [])) {
      if (e is! Map) continue;
      final url = (e['webpage_url'] ?? e['url'])?.toString() ?? '';
      if (!url.startsWith('http')) continue;
      entries.add((url: url, title: (e['title'] ?? url).toString()));
    }
    setState(() {
      _mediaTitle = info['title']?.toString();
      _mediaDuration = null;
      _apiQualities = null;
      _entries = entries;
      _selected
        ..clear()
        ..addAll(List.generate(
            min(entries.length, DownloadManager.maxQueue), (i) => i));
      _infoUrl = _urlController.text.trim();
    });
    if (entries.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _notify('A playlist não tem vídeos disponíveis.');
      });
    }
  }

  Future<void> _downloadPlaylist() async {
    final entries = _entries;
    if (entries == null || _selected.isEmpty || _downloading) return;
    setState(() => _downloading = true);
    final type = _audio ? MediaType.audio : MediaType.video;
    var added = 0;
    String? error;
    for (final index in _selected.toList()..sort()) {
      final entry = entries[index];
      final res = await DownloadManager.instance.start(
        url: entry.url,
        title: entry.title,
        platform: PlatformType.fromString(entry.url),
        type: type,
        quality: _audio
            ? 'MP3'
            : (_playlistHeight == null ? 'Melhor' : '${_playlistHeight}p'),
        height: _audio ? null : _playlistHeight,
      );
      if (res.jobId == null) {
        error = res.message;
        break;
      }
      added++;
    }
    if (!mounted) return;
    setState(() => _downloading = false);
    if (error == null) _reset();
    _notify(error ?? '$added downloads pedidos. Acompanha em Downloads.');
  }

  Widget _buildPlaylist() {
    final entries = _entries!;
    final limit = min(entries.length, DownloadManager.maxQueue);
    final all = _selected.length == limit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${_mediaTitle ?? 'Playlist'} · ${entries.length} vídeos',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.textOf(context),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Vídeo MP4')),
            ButtonSegment(value: true, label: Text('Áudio MP3')),
          ],
          selected: {_audio},
          onSelectionChanged: (v) => setState(() => _audio = v.first),
        ),
        if (!_audio) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final height in <int?>[null, 1080, 720, 480])
                ChoiceChip(
                  label: Text(height == null ? 'Melhor' : '${height}p'),
                  selected: _playlistHeight == height,
                  onSelected: (_) => setState(() => _playlistHeight = height),
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        CheckboxListTile(
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(entries.length > DownloadManager.maxQueue
              ? 'Selecionar os primeiros ${DownloadManager.maxQueue}'
              : 'Selecionar tudo'),
          value: all,
          onChanged: (_) => setState(() {
            _selected.clear();
            if (!all) {
              _selected.addAll(List.generate(limit, (i) => i));
            }
          }),
        ),
        SizedBox(
          height: 260,
          child: ListView.builder(
            itemCount: entries.length,
            itemBuilder: (context, i) => CheckboxListTile(
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                entries[i].title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              value: _selected.contains(i),
              onChanged: (v) {
                if (v == true && _selected.length >= DownloadManager.maxQueue) {
                  _notify('No máximo ${DownloadManager.maxQueue} de cada vez.');
                  return;
                }
                setState(
                    () => v == true ? _selected.add(i) : _selected.remove(i));
              },
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        GradientButton(
          label: _downloading
              ? 'A pedir os downloads...'
              : 'Descarregar ${_selected.length} selecionados',
          onPressed: _downloading || _selected.isEmpty
              ? null
              : _downloadPlaylist,
        ),
        const SizedBox(height: AppSpacing.lg),
      ],
    );
  }

  void _applyInfo(Map<String, dynamic> info) {
    _info = info;
    if (info['type'] == 'playlist') return _applyPlaylist(info);
    _entries = null;
    final title = (info['title'] ?? info['name'])?.toString();
    final extractor = (info['platform'] ?? info['extractor'] ?? '').toString();
    final durationSecs = info['duration'];
    String? formattedDur;
    if (durationSecs is num && durationSecs > 0) {
      final durInt = durationSecs.round();
      final m = (durInt ~/ 60).toString().padLeft(2, '0');
      final s = (durInt % 60).toString().padLeft(2, '0');
      formattedDur = '$m:$s';
    } else if (info['duration_string'] != null) {
      formattedDur = info['duration_string'].toString();
    }

    final rawFormats = info['formats'] ?? info['qualities'];
    final parsed = <QualityOption>[];
    if (rawFormats is List) {
      final seenKeys = <String>{};
      for (final f in rawFormats) {
        if (f is! Map) continue;
        final fid = f['format_id']?.toString();
        final sizeBytes = f['filesize'] ?? f['filesize_approx'] ?? f['size'];
        final sizeMb = sizeBytes is num ? sizeBytes / (1024 * 1024) : 0.0;

        if (_audio) {
          final abr = f['abr'];
          final hasVideo =
              (f['vcodec'] != null && f['vcodec'].toString() != 'none');
          // O X e outros não dizem o codec: se tem altura, é vídeo.
          if (hasVideo || f['height'] != null ||
              f['acodec']?.toString() == 'none') {
            continue;
          }
          final label = abr is num ? '${abr.round()} kbps' : 'Áudio';
          if (seenKeys.add(label)) {
            parsed.add(
              QualityOption(
                resolution: abr is num ? '${abr.round()}k' : 'MP3',
                label: label,
                format: 'MP3',
                sizeMb: 0,
                isBest: parsed.isEmpty,
                formatId: fid,
              ),
            );
          }
        } else {
          final h = f['height'];
          if (h is num && h >= 144 && seenKeys.add('${h.toInt()}')) {
            parsed.add(
              QualityOption(
                resolution: '${h.toInt()}p',
                label: h >= 1080
                    ? 'Full HD'
                    : h >= 720
                    ? 'HD'
                    : h >= 480
                    ? 'SD'
                    : 'Low',
                format: 'MP4',
                sizeMb: sizeMb > 0 ? sizeMb : 0.0,
                isBest: h >= 1080,
                formatId: fid,
              ),
            );
          }
        }
      }
      if (!_audio) {
        parsed.sort((a, b) {
          final ah = int.tryParse(a.resolution.replaceAll('p', '')) ?? 0;
          final bh = int.tryParse(b.resolution.replaceAll('p', '')) ?? 0;
          return bh.compareTo(ah);
        });
      }
    }

    setState(() {
      _mediaTitle = title;
      _mediaDuration = formattedDur;
      _mediaPlatformLabel = extractor.isNotEmpty
          ? extractor
          : _selectedPlatform.label;
      if (parsed.isNotEmpty) {
        _apiQualities = parsed;
        _selectedQualityIndex = 0;
      }
      _selectedPlatform = PlatformType.fromString(extractor);
      _infoUrl = _urlController.text.trim();
    });
  }

  Future<void> _fetchInfo() async {
    final url = _urlController.text.trim();
    if (url.isEmpty || _fetching) return;
    setState(() => _fetching = true);
    final res = await ApiService.instance.fetchMediaInfo(url);
    if (!mounted) return;
    setState(() => _fetching = false);
    if (url != _urlController.text.trim()) return;
    if (res.data != null) {
      _applyInfo(res.data!);
    } else {
      _notify(res.error ?? 'Não foi possível obter informações.');
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted || data?.text == null || data!.text!.trim().isEmpty) return;
    setState(() {
      _urlController.text = data.text!.trim();
    });
    await _fetchInfo();
  }

  Future<void> _startDownload() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      _notify('Cola primeiro o link do vídeo ou áudio.');
      return;
    }

    final chosen = _qualities[_selectedQualityIndex];
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _downloading = true);
    final res = await DownloadManager.instance.start(
      url: url,
      title: _mediaTitle ?? url,
      platform: _mediaTitle != null
          ? _selectedPlatform
          : PlatformType.fromString(url),
      type: _audio ? MediaType.audio : MediaType.video,
      quality: chosen.resolution,
      height: _audio
          ? null
          : int.tryParse(chosen.resolution.replaceAll('p', '')),
      formatId: _audio ? chosen.formatId : null,
    );
    if (!mounted) return;
    setState(() {
      _downloading = false;
      if (res.jobId != null) {
        _jobId = res.jobId;
        _jobUrl = url;
      }
    });
    if (res.jobId == null) _notify(res.message);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettingsController.instance,
      builder: (context, _) => _buildScreen(context),
    );
  }

  Widget _buildScreen(BuildContext context) {
    final busy = _jobIsCurrent;

    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            const VidSnapAppBar(title: 'Descarregar'),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xs,
                  AppSpacing.lg,
                  AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // URL input pill + Paste / Fetch buttons
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceOf(context),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: AppColors.borderOf(context)),
                        boxShadow: AppColors.isDark(context)
                            ? null
                            : AppShadows.card,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.link_rounded,
                            size: 18,
                            color: AppColors.mutedOf(context),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _urlController,
                              textInputAction: TextInputAction.search,
                              onSubmitted: (_) => _fetchInfo(),
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textOf(context),
                              ),
                              decoration: InputDecoration(
                                hintText: 'Cola o link (YouTube, Facebook, Instagram, TikTok…)',
                                hintStyle: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.mutedOf(context),
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Pesquisar info',
                            onPressed: _fetching ? null : _fetchInfo,
                            icon: _fetching
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(
                                    Icons.search_rounded,
                                    size: 19,
                                    color: AppColors.accentTextOf(context),
                                  ),
                          ),
                          Material(
                            color: AppColors.surfaceTintOf(context),
                            borderRadius: BorderRadius.circular(10),
                            child: InkWell(
                              onTap: _pasteFromClipboard,
                              borderRadius: BorderRadius.circular(10),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                child: Text(
                                  'Colar',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.accentTextOf(context),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    _buildCurrentJob(),

                    // Media preview card (live API data only)
                    if (_mediaTitle != null && !busy) ...[
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceOf(context),
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          border: Border.all(
                            color: AppColors.borderOf(context),
                          ),
                          boxShadow: AppColors.isDark(context)
                              ? null
                              : AppShadows.card,
                        ),
                        child: Row(
                          children: [
                            MediaThumbnail(
                              type: _audio
                                  ? MediaType.audio
                                  : MediaType.video,
                              size: 62,
                              borderRadius: 14,
                              showPlayOverlay: true,
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _mediaTitle!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      height: 1.25,
                                      color: AppColors.textOf(context),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      PlatformIconBox(
                                        platform: _selectedPlatform,
                                        size: 16,
                                        borderRadius: 4,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          _mediaDuration != null
                                              ? '${_mediaPlatformLabel ?? _selectedPlatform.label} · $_mediaDuration'
                                              : (_mediaPlatformLabel ??
                                                    _selectedPlatform.label),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: AppColors.mutedOf(context),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],

                    if (_entries != null)
                      _buildPlaylist()
                    else ...[
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(
                                value: false,
                                icon: Icon(Icons.videocam_outlined),
                                label: Text('Vídeo MP4')),
                            ButtonSegment(
                                value: true,
                                icon: Icon(Icons.music_note_rounded),
                                label: Text('Áudio MP3')),
                          ],
                          selected: {_audio},
                          onSelectionChanged: (v) => _setAudio(v.first),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        _audio
                            ? 'Qualidade do áudio'
                            : 'Qualidade do vídeo',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      ...List.generate(_qualities.length, (index) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: QualityOptionTile(
                            option: _qualities[index],
                            selected: index == _selectedQualityIndex,
                            onTap: () =>
                                setState(() => _selectedQualityIndex = index),
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),

            if (_entries == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: GradientButton(
                  label: _downloading
                      ? 'A iniciar...'
                      : busy
                      ? 'A descarregar…'
                      : (_audio
                            ? 'Descarregar MP3'
                            : 'Descarregar vídeo'),
                  icon: Icons.download_rounded,
                  gradient: _audio
                      ? AppColors.audioGradient
                      : AppColors.brandGradient,
                  onPressed: _downloading || busy ? null : _startDownload,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
