import 'dart:async';
import '../controllers/app_settings_controller.dart';
import '../models/media_models.dart';
import 'api_service.dart';
import 'platform_bridge.dart';

/// Acompanha os downloads em segundo plano, qualquer que seja o ecrã aberto:
/// consulta o progresso no servidor, guarda o ficheiro no telemóvel e
/// sincroniza o histórico do utilizador.
class DownloadManager {
  DownloadManager._();

  static final DownloadManager instance = DownloadManager._();

  final _settings = AppSettingsController.instance;
  Timer? _timer;
  bool _polling = false;
  final Set<String> _transferring = {};

  /// Downloads por acabar e transferências ao mesmo tempo (iguais aos do servidor).
  static const maxQueue = 100;
  static const maxParallel = 5;
  String _syncedUser = '';

  void init() {
    _settings.addListener(_onChange);
    _onChange();
  }

  void _onChange() {
    final needsPolling = _settings.isAuthenticated &&
        _settings.activeTasks.any((t) => t.status != DownloadStatus.failed);
    if (needsPolling) {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => _poll());
    } else {
      _timer?.cancel();
      _timer = null;
    }

    final user = _settings.isAuthenticated ? _settings.userId : '';
    if (user != _syncedUser) {
      _syncedUser = user;
      if (user.isNotEmpty) sync();
    }
  }

  /// Traz do servidor os downloads desta conta que o telemóvel não conhece.
  Future<void> sync() async {
    final user = _settings.userId;
    final jobs = await ApiService.instance.listJobs();
    if (user != _settings.userId) return;

    for (final job in jobs.reversed) {
      final id = job['id']?.toString() ?? '';
      if (id.isEmpty ||
          _settings.isHidden(id) ||
          _settings.isDownloaded(id) ||
          _settings.activeTasks.any((t) => t.id == id)) {
        continue;
      }
      final status = job['status']?.toString();
      final type = MediaType.fromString(job['mode']?.toString());
      final url = job['url']?.toString();
      final title = (job['title'] ?? job['filename'] ?? url ?? 'Sem título')
          .toString();
      if (status == 'done') {
        await _settings.addDownload(
          MediaItem(
            id: id,
            title: title,
            platform: PlatformType.fromString(url),
            type: type,
            qualityLabel: type.isAudio ? 'MP3' : 'HD',
            sizeMb: 0,
            duration: Duration.zero,
            subtitleTag: 'No servidor',
            sourceUrl: url,
            createdAtIso: job['created_at']?.toString(),
          ),
        );
      } else if (status == 'queued' ||
          status == 'downloading' ||
          status == 'processing') {
        await _settings.addActiveTask(
          DownloadTask(
            id: id,
            title: title,
            platform: PlatformType.fromString(url),
            type: type,
            subtitle: type.formatLabel,
            progress: 0,
            downloadedMb: 0,
            totalMb: 0,
            speedLabel: 'A sincronizar...',
            etaLabel: '',
            status: DownloadStatus.queued,
            sourceUrl: url,
          ),
        );
      }
    }
  }

  /// Pede um novo download. Devolve o id do job ou a mensagem de erro.
  Future<({String? jobId, String message})> start({
    required String url,
    required String title,
    required PlatformType platform,
    required MediaType type,
    required String quality,
    int? height,
    String? formatId,
  }) async {
    final res = await ApiService.instance.startDownload(
      url: url,
      kind: type.name,
      height: height,
      formatId: formatId,
    );
    final jobId = res.jobId;
    if (!res.ok || jobId == null) return (jobId: null, message: res.message);
    unawaited(PlatformBridge.instance.requestNotifications());

    await _settings.addActiveTask(
      DownloadTask(
        id: jobId,
        title: title,
        platform: platform,
        type: type,
        subtitle: '$quality · ${type.formatLabel}',
        progress: 0,
        downloadedMb: 0,
        totalMb: 0,
        speedLabel: 'Na fila do servidor...',
        etaLabel: '',
        status: DownloadStatus.queued,
        sourceUrl: url,
        height: height,
        formatId: formatId,
      ),
    );
    return (jobId: jobId, message: res.message);
  }

  final _convertRequests = <String>{};

  /// Cria um MP3 a partir de um vídeo já descarregado. Devolve a mensagem a mostrar.
  Future<String> convertToMp3(MediaItem item) async {
    if (!_convertRequests.add(item.id)) return 'A conversão já foi pedida.';
    try {
      final res = await ApiService.instance
          .convertToMp3(jobId: item.id, localPath: item.localPath);
      final id = res.jobId;
      if (id == null) return res.message;
      await _settings.addActiveTask(
        DownloadTask(
          id: id,
          title: item.title,
          platform: item.platform,
          type: MediaType.audio,
          subtitle: 'Conversão · MP3',
          progress: 0,
          downloadedMb: 0,
          totalMb: 0,
          speedLabel: 'Na fila do servidor...',
          etaLabel: '',
          status: DownloadStatus.queued,
        ),
      );
      return 'A converter para MP3. Acompanha o progresso nos downloads.';
    } finally {
      _convertRequests.remove(item.id);
    }
  }

  Future<void> cancel(String id) async {
    await _settings.removeActiveTask(id);
    await ApiService.instance.deleteJob(id);
  }

  Future<String> retry(DownloadTask task) async {
    final url = task.sourceUrl;
    if (url == null || url.isEmpty) return 'Este download já não tem link.';
    // Se o ficheiro está pronto no servidor, basta voltar a transferi-lo.
    final current = await ApiService.instance.fetchProgress(task.id);
    if (current?['status'] == 'done') {
      await _settings.updateActiveTask(
        task.copyWith(status: DownloadStatus.queued, speedLabel: 'A retomar...'),
      );
      return 'A retomar a transferência.';
    }
    final res = await start(
      url: url,
      title: task.title,
      platform: task.platform,
      type: task.type,
      quality: task.subtitle.split(' · ').first,
      height: task.height,
      formatId: task.formatId,
    );
    if (res.jobId != null) await cancel(task.id);
    return res.message;
  }

  /// Apaga o item no telemóvel e no servidor.
  Future<void> delete(String id) async {
    await _settings.deleteDownload(id);
    await ApiService.instance.deleteJob(id);
  }

  /// Guarda no telemóvel um item que só existe no servidor.
  Future<({bool ok, String message, String? path})> saveToDevice(
    MediaItem item,
  ) async {
    final user = _settings.userId;
    final info = await ApiService.instance.fetchProgress(item.id);
    if (info?['status'] != 'done') {
      return (
        ok: false,
        message: 'O ficheiro já não está no servidor. Descarrega o link de novo.',
        path: null,
      );
    }
    final res = await ApiService.instance.downloadFileToDevice(
      jobId: item.id,
      suggestedFilename:
          (info?['filename'] ?? '${item.title}.${item.type.isAudio ? 'mp3' : 'mp4'}')
              .toString(),
    );
    if (!res.ok || user != _settings.userId) {
      return (ok: false, message: res.error ?? 'Falha ao guardar.', path: null);
    }
    await _settings.addDownload(
      MediaItem(
        id: item.id,
        title: item.title,
        platform: item.platform,
        type: item.type,
        qualityLabel: item.qualityLabel,
        sizeMb: res.sizeMb,
        duration: item.duration,
        subtitleTag: 'Guardado',
        sourceUrl: item.sourceUrl,
        localPath: res.localPath,
        createdAtIso: item.createdAtIso,
      ),
    );
    unawaited(ApiService.instance.releaseFile(item.id));
    return (ok: true, message: 'Guardado no telemóvel.', path: res.localPath);
  }

  DownloadTask? _task(String id) =>
      _settings.activeTasks.where((t) => t.id == id).firstOrNull;

  Future<void> _poll() async {
    if (_polling) return;
    _polling = true;
    try {
      final user = _settings.userId;
      for (final task in List.of(_settings.activeTasks)) {
        if (task.status == DownloadStatus.failed ||
            _transferring.contains(task.id)) {
          continue;
        }
        final result = await ApiService.instance.fetchProgressResult(task.id);
        // Sessão mudou ou tarefa cancelada entretanto.
        if (user != _settings.userId) return;
        if (_task(task.id) == null) continue;
        if (result.statusCode == 404) {
          await _fail(task, 'O servidor já não tem esta transferência.');
          continue;
        }
        final data = result.data;
        if (data == null) continue;

        // A API envia sempre a percentagem de 0 a 100.
        final progress =
            (((data['percent'] as num?) ?? 0) / 100).clamp(0.0, 1.0).toDouble();
        final title = data['title']?.toString();

        switch (data['status']) {
          case 'done':
            // Sem await: um ficheiro grande não pode parar os outros.
            // Os que não couberem ficam prontos no servidor até haver vaga.
            if (_transferring.length < maxParallel) {
              unawaited(_transfer(task, data, user));
            }
          case 'cancelled':
            await _settings.removeActiveTask(task.id);
          case 'error':
            await _fail(task, (data['error'] ?? 'Erro no servidor.').toString());
          case 'queued':
            break;
          default:
            await _settings.updateActiveTask(
              task.copyWith(
                title: (title != null && title.isNotEmpty) ? title : null,
                progress: progress,
                totalMb: 0,
                downloadedMb: 0,
                status: DownloadStatus.downloading,
                converting: true,
                speedLabel: 'A converter no servidor…',
                etaLabel: '',
              ),
            );
        }
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> _fail(DownloadTask task, String message) {
    unawaited(PlatformBridge.instance.notify(
      key: task.id,
      title: 'O download falhou',
      text: task.title,
      link: 'flwdownloader://progress',
    ));
    return _settings.updateActiveTask(
        task.copyWith(
          converting: false,
          status: DownloadStatus.failed,
          speedLabel: message,
          etaLabel: '',
        ),
      );
  }

  static String _speed(double bytesPerSecond) =>
      bytesPerSecond >= 1024 * 1024
          ? '${(bytesPerSecond / (1024 * 1024)).toStringAsFixed(1)} MB/s'
          : '${(bytesPerSecond / 1024).round()} KB/s';

  static String _remaining(int seconds) => seconds >= 60
      ? 'faltam ${seconds ~/ 60} min ${seconds % 60} s'
      : 'faltam $seconds s';

  Future<void> _transfer(
    DownloadTask task,
    Map<String, dynamic> data,
    String user,
  ) async {
    if (!_transferring.add(task.id)) return;
    try {
      // Fase 2: descarga para o telemóvel, com métricas medidas aqui.
      await _settings.updateActiveTask(task.copyWith(
        progress: 0,
        converting: false,
        status: DownloadStatus.downloading,
        speedLabel: 'A iniciar o download…',
        etaLabel: '',
      ));
      final clock = Stopwatch()..start();
      var lastUpdate = 0;
      final res = await ApiService.instance.downloadFileToDevice(
        jobId: task.id,
        suggestedFilename: (data['filename'] ??
                '${task.title}.${task.type.isAudio ? 'mp3' : 'mp4'}')
            .toString(),
        onReceiveProgress: (received, total) {
          if (total <= 0 || user != _settings.userId || _task(task.id) == null) {
            return;
          }
          final ms = clock.elapsedMilliseconds;
          if (ms - lastUpdate < 250 && received < total) return;
          lastUpdate = ms;
          final bytesPerSecond = ms > 0 ? received * 1000 / ms : 0.0;
          final seconds = bytesPerSecond > 0
              ? ((total - received) / bytesPerSecond).ceil()
              : 0;
          _settings.updateActiveTask(
            task.copyWith(
              progress: received / total,
              downloadedMb: received / (1024 * 1024),
              totalMb: total / (1024 * 1024),
              status: DownloadStatus.downloading,
              converting: false,
              speedLabel: _speed(bytesPerSecond),
              etaLabel: seconds > 0 ? _remaining(seconds) : '',
            ),
          );
        },
      );
      if (user != _settings.userId || _task(task.id) == null) return;
      if (!res.ok) {
        await _fail(task, res.error ?? 'Falha ao transferir o ficheiro.');
        return;
      }
      await _settings.completeActiveTask(
        task.id,
        MediaItem(
          id: task.id,
          title: (data['title'] ?? task.title).toString(),
          platform: task.platform,
          type: task.type,
          qualityLabel: task.subtitle.split(' · ').first,
          sizeMb: res.sizeMb,
          duration: Duration.zero,
          subtitleTag: 'Guardado',
          sourceUrl: task.sourceUrl,
          localPath: res.localPath,
          createdAtIso: DateTime.now().toIso8601String(),
        ),
      );
      unawaited(PlatformBridge.instance.notify(
        key: task.id,
        title: 'Download concluído',
        text: task.title,
        link: 'flwdownloader://download/${task.id}',
      ));
      // Só depois de guardado: se a transferência falhar, o ficheiro fica.
      unawaited(ApiService.instance.releaseFile(task.id));
    } finally {
      _transferring.remove(task.id);
    }
  }
}
