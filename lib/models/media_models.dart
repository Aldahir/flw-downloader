enum PlatformType {
  facebook,
  instagram,
  tiktok,
  youtube,
  other;

  String get label => switch (this) {
        PlatformType.facebook => 'Facebook',
        PlatformType.instagram => 'Instagram',
        PlatformType.tiktok => 'TikTok',
        PlatformType.youtube => 'YouTube',
        PlatformType.other => 'Web',
      };

  static PlatformType fromString(String? raw) {
    final s = (raw ?? '').toLowerCase();
    if (s.contains('insta')) return PlatformType.instagram;
    if (s.contains('tik')) return PlatformType.tiktok;
    if (s.contains('youtu')) return PlatformType.youtube;
    if (s.contains('facebook') || s.contains('fb.watch')) {
      return PlatformType.facebook;
    }
    return PlatformType.other;
  }
}

enum MediaType {
  video,
  audio;

  bool get isAudio => this == MediaType.audio;
  String get formatLabel => isAudio ? 'MP3' : 'MP4';

  static MediaType fromString(String? raw) {
    final s = (raw ?? '').toLowerCase();
    return (s == 'audio' || s == 'mp3') ? MediaType.audio : MediaType.video;
  }
}

enum DownloadStatus {
  downloading,
  paused,
  queued,
  completed,
  failed;

  static DownloadStatus fromString(String? raw) {
    return DownloadStatus.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => DownloadStatus.queued,
    );
  }
}

class MediaItem {
  const MediaItem({
    required this.id,
    required this.title,
    required this.platform,
    required this.type,
    required this.qualityLabel,
    required this.sizeMb,
    required this.duration,
    required this.subtitleTag,
    this.sourceUrl,
    this.localPath,
    this.createdAtIso,
  });

  final String id;
  final String title;
  final PlatformType platform;
  final MediaType type;
  final String qualityLabel;
  final double sizeMb;
  final Duration duration;
  final String subtitleTag;
  final String? sourceUrl;
  final String? localPath;
  final String? createdAtIso;

  String get formattedSize =>
      sizeMb > 0 ? '${sizeMb.toStringAsFixed(1)} MB' : '—';

  String get summaryMeta =>
      '$qualityLabel · ${type.formatLabel} · $formattedSize';

  String get formattedDuration {
    final mins = duration.inMinutes.toString().padLeft(2, '0');
    final secs = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'platform': platform.name,
        'type': type.name,
        'qualityLabel': qualityLabel,
        'sizeMb': sizeMb,
        'durationSeconds': duration.inSeconds,
        'subtitleTag': subtitleTag,
        if (sourceUrl != null) 'sourceUrl': sourceUrl,
        if (localPath != null) 'localPath': localPath,
        if (createdAtIso != null) 'createdAtIso': createdAtIso,
      };

  factory MediaItem.fromJson(Map<String, dynamic> j) => MediaItem(
        id: (j['id'] ?? '').toString(),
        title: (j['title'] ?? 'Sem título').toString(),
        platform: PlatformType.fromString(j['platform']?.toString()),
        type: MediaType.fromString(j['type']?.toString()),
        qualityLabel: (j['qualityLabel'] ?? 'HD').toString(),
        sizeMb: (j['sizeMb'] is num) ? (j['sizeMb'] as num).toDouble() : 0.0,
        duration: Duration(
          seconds: (j['durationSeconds'] is num)
              ? (j['durationSeconds'] as num).round()
              : 0,
        ),
        subtitleTag: (j['subtitleTag'] ?? '').toString(),
        sourceUrl: j['sourceUrl']?.toString(),
        localPath: j['localPath']?.toString(),
        createdAtIso: j['createdAtIso']?.toString(),
      );
}

class QualityOption {
  const QualityOption({
    required this.resolution,
    required this.label,
    required this.format,
    required this.sizeMb,
    this.isBest = false,
    this.formatId,
  });

  final String resolution;
  final String label;
  final String format;
  final double sizeMb;
  final bool isBest;
  final String? formatId;

  String get meta => sizeMb > 0
      ? '$format · ${sizeMb.toStringAsFixed(1)} MB'
      : format;
}

class DownloadTask {
  const DownloadTask({
    required this.id,
    required this.title,
    required this.platform,
    required this.type,
    required this.subtitle,
    required this.progress,
    required this.downloadedMb,
    required this.totalMb,
    required this.speedLabel,
    required this.etaLabel,
    required this.status,
    this.sourceUrl,
    this.height,
    this.formatId,
    this.converting = false,
  });

  final String id;
  final String title;
  final PlatformType platform;
  final MediaType type;
  final String subtitle;
  final double progress;
  final double downloadedMb;
  final double totalMb;
  final String speedLabel;
  final String etaLabel;
  final DownloadStatus status;
  final String? sourceUrl;

  /// Qualidade pedida, guardada para permitir repetir o download.
  final int? height;
  final String? formatId;

  /// Fase 1: o servidor ainda está a obter/converter o ficheiro.
  final bool converting;

  DownloadTask copyWith({
    String? title,
    double? progress,
    double? downloadedMb,
    double? totalMb,
    DownloadStatus? status,
    String? speedLabel,
    String? etaLabel,
    bool? converting,
  }) {
    return DownloadTask(
      id: id,
      title: title ?? this.title,
      platform: platform,
      type: type,
      subtitle: subtitle,
      progress: progress ?? this.progress,
      downloadedMb: downloadedMb ?? this.downloadedMb,
      totalMb: totalMb ?? this.totalMb,
      speedLabel: speedLabel ?? this.speedLabel,
      etaLabel: etaLabel ?? this.etaLabel,
      status: status ?? this.status,
      sourceUrl: sourceUrl,
      converting: converting ?? this.converting,
      height: height,
      formatId: formatId,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'platform': platform.name,
        'type': type.name,
        'subtitle': subtitle,
        'progress': progress,
        'downloadedMb': downloadedMb,
        'totalMb': totalMb,
        'speedLabel': speedLabel,
        'etaLabel': etaLabel,
        'status': status.name,
        if (sourceUrl != null) 'sourceUrl': sourceUrl,
        if (height != null) 'height': height,
        if (formatId != null) 'formatId': formatId,
        'converting': converting,
      };

  factory DownloadTask.fromJson(Map<String, dynamic> j) => DownloadTask(
        id: (j['id'] ?? '').toString(),
        title: (j['title'] ?? 'Sem título').toString(),
        platform: PlatformType.fromString(j['platform']?.toString()),
        type: MediaType.fromString(j['type']?.toString()),
        subtitle: (j['subtitle'] ?? '').toString(),
        progress:
            (j['progress'] is num) ? (j['progress'] as num).toDouble() : 0.0,
        downloadedMb: (j['downloadedMb'] is num)
            ? (j['downloadedMb'] as num).toDouble()
            : 0.0,
        totalMb:
            (j['totalMb'] is num) ? (j['totalMb'] as num).toDouble() : 0.0,
        speedLabel: (j['speedLabel'] ?? '').toString(),
        etaLabel: (j['etaLabel'] ?? '').toString(),
        status: DownloadStatus.fromString(j['status']?.toString()),
        sourceUrl: j['sourceUrl']?.toString(),
        height: (j['height'] as num?)?.toInt(),
        formatId: j['formatId']?.toString(),
        converting: j['converting'] == true,
      );
}
