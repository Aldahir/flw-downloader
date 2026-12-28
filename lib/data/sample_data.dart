import '../models/media_models.dart';

/// All sample/mock records were removed; runtime data comes strictly from the API
/// and persisted user storage via [AppSettingsController].
abstract final class SampleData {
  static const List<QualityOption> videoQualities = [];
  static const List<QualityOption> audioQualities = [];
  static const List<DownloadTask> activeDownloads = [];
  static const List<DownloadTask> completedDownloads = [];
  static const List<MediaItem> downloads = [];
}
