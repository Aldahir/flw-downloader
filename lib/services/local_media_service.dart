import 'dart:io';
import 'package:dio/dio.dart';
import 'package:ffmpeg_kit_flutter_new_min/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min/return_code.dart';
import 'package:path_provider/path_provider.dart';
import 'package:whisper_ggml/whisper_ggml.dart';

/// Handles real local media operations:
/// - FFmpeg (bundled natively via `ffmpeg_kit_flutter_new_min`, no fake download)
/// - Whisper (`ggml-base.bin` model downloaded via Dio to app documents)
class LocalMediaService {
  LocalMediaService._();

  static final LocalMediaService instance = LocalMediaService._();

  static const String whisperModelFileName = 'ggml-base.bin';

  /// Official HuggingFace whisper.cpp base model URL (~142 MB).
  static const String whisperModelUrl =
      'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.bin';

  Future<Directory> _modelsDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/FlowDownloader/models');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// O caminho onde o motor Whisper (whisper_ggml) procura o modelo.
  Future<String> getWhisperModelPath() async {
    final path = await WhisperController().getPath(WhisperModel.base);
    // Versões anteriores guardavam o modelo noutra pasta.
    final old = File('${(await _modelsDir()).path}/$whisperModelFileName');
    if (await old.exists() && !await File(path).exists()) {
      await old.rename(path);
    }
    return path;
  }

  /// Transcreve um ficheiro de áudio ou vídeo no próprio telemóvel.
  Future<String?> transcribe(
    String mediaPath, {
    void Function(int percent)? onProgress,
  }) async {
    final result = await WhisperController().transcribe(
      model: WhisperModel.base,
      audioPath: mediaPath,
      lang: 'auto',
      withSegments: true,
      onProgress: onProgress,
    );
    if (result == null) return null;
    String stamp(Duration d) =>
        '[${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}]';
    final segments = result.transcription.segments ?? const [];
    return segments.isEmpty
        ? result.transcription.text.trim()
        : segments.map((s) => '${stamp(s.fromTs)} ${s.text.trim()}').join('\n');
  }

  /// Checks on disk whether the real Whisper model file exists and is non-truncated.
  Future<bool> isWhisperModelInstalled() async {
    try {
      final path = await getWhisperModelPath();
      final f = File(path);
      if (!await f.exists()) return false;
      final size = await f.length();
      // ggml-base.bin is ~142 MB; treat anything under 10 MB as incomplete.
      return size > 10 * 1024 * 1024;
    } catch (_) {
      return false;
    }
  }

  /// FFmpeg is statically/natively bundled in the app via `ffmpeg_kit_flutter_new_min`.
  Future<bool> isFfmpegReady() async {
    try {
      final session = await FFmpegKit.execute('-version');
      final rc = await session.getReturnCode();
      return ReturnCode.isSuccess(rc);
    } catch (_) {
      return false;
    }
  }

  /// Downloads the real Whisper `ggml-base.bin` file to local device storage.
  Future<({bool ok, String? path, double sizeMb, String? error})>
      downloadWhisperModel({
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final targetPath = await getWhisperModelPath();
    final tmpPath = '$targetPath.part';
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(minutes: 15),
        followRedirects: true,
      ),
    );

    try {
      await dio.download(
        whisperModelUrl,
        tmpPath,
        cancelToken: cancelToken,
        onReceiveProgress: onProgress,
      );

      final tmpFile = File(tmpPath);
      final bytes = await tmpFile.exists() ? await tmpFile.length() : 0;
      if (bytes <= 10 * 1024 * 1024) {
        if (await tmpFile.exists()) await tmpFile.delete();
        return (
          ok: false,
          path: null,
          sizeMb: 0.0,
          error: 'O ficheiro descarregado está incompleto.',
        );
      }

      final targetFile = File(targetPath);
      if (await targetFile.exists()) await targetFile.delete();
      await tmpFile.rename(targetPath);

      return (
        ok: true,
        path: targetPath,
        sizeMb: bytes / (1024 * 1024),
        error: null,
      );
    } on DioException catch (e) {
      final tmpFile = File(tmpPath);
      if (await tmpFile.exists()) await tmpFile.delete();
      return (
        ok: false,
        path: null,
        sizeMb: 0.0,
        error: e.type == DioExceptionType.cancel
            ? 'Download cancelado.'
            : 'Falha ao descarregar modelo Whisper (${e.message ?? 'sem ligação'}).',
      );
    } catch (e) {
      final tmpFile = File(tmpPath);
      if (await tmpFile.exists()) await tmpFile.delete();
      return (
        ok: false,
        path: null,
        sizeMb: 0.0,
        error: 'Erro ao guardar modelo: $e',
      );
    }
  }

  /// Merges a local video track and audio track into an MP4 without re-encoding.
  Future<bool> mergeVideoAndAudio({
    required String videoPath,
    required String audioPath,
    required String outputPath,
  }) async {
    final cmd = '-y -i "$videoPath" -i "$audioPath" -c copy "$outputPath"';
    final session = await FFmpegKit.execute(cmd);
    final rc = await session.getReturnCode();
    return ReturnCode.isSuccess(rc);
  }
}
