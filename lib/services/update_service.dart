import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../app_version.dart';
import '../controllers/app_settings_controller.dart';
import 'platform_bridge.dart';

/// A versão mais recente publicada no servidor.
class Release {
  const Release({
    required this.version,
    required this.build,
    required this.path,
    required this.sha256,
    required this.size,
    required this.notesPath,
  });

  final String version;
  final int build;
  final String path;
  final String sha256;
  final int size;
  final String notesPath;

  /// `null` quando a resposta não traz uma versão completa e de confiança.
  static Release? parse(Map<String, dynamic> data) {
    final version = data['version'];
    final build = data['build'];
    final path = data['url'];
    final sum = data['sha256'];
    final notes = data['notes_url'];
    if (version is! String || build is! int || path is! String || sum is! String) {
      return null;
    }
    // Só se descarrega do próprio servidor e só com uma soma SHA-256 válida.
    if (!path.startsWith('/download/') ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(sum)) {
      return null;
    }
    return Release(
      version: version,
      build: build,
      path: path,
      sha256: sum,
      size: (data['size'] as num?)?.toInt() ?? 0,
      notesPath: notes is String && notes.startsWith('/') ? notes : '/versoes',
    );
  }

  bool get isNewer => build > AppVersion.build;

  String get notesUrl =>
      '${AppSettingsController.instance.apiBaseUrl}$notesPath';
}

enum UpdateState { available, current, unreachable }

class UpdateService {
  UpdateService._();

  /// A app só se instala sozinha em Android; no iOS mostra apenas as novidades.
  static bool get canInstall => Platform.isAndroid;

  /// O APK certo para este telemóvel: o de 64 bits sempre que ele o aceite,
  /// mesmo que a app instalada seja a de 32.
  static Future<({String model, String abi})> device() async {
    final info = await PlatformBridge.instance.deviceInfo();
    final abis = info?.abis ?? const <String>[];
    final abi = abis.contains('arm64-v8a')
        ? 'arm64-v8a'
        : abis.contains('armeabi-v7a') || Abi.current() == Abi.androidArm
            ? 'armeabi-v7a'
            : 'arm64-v8a';
    return (model: info?.model ?? '', abi: abi);
  }

  static Dio _client() => Dio(
        BaseOptions(
          baseUrl: AppSettingsController.instance.apiBaseUrl,
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );

  static Future<({UpdateState state, Release? release, String owner})>
      check() async {
    final abi = (await device()).abi;
    try {
      final res = await _client().get<Map<String, dynamic>>(
        '/api/app/version',
        queryParameters: {'abi': abi},
      );
      final data = res.data ?? const {};
      final owner = data['owner'] is String
          ? data['owner'] as String
          : AppVersion.owner;
      final release = Release.parse(data);
      return release != null && release.isNewer
          ? (state: UpdateState.available, release: release, owner: owner)
          : (state: UpdateState.current, release: release, owner: owner);
    } on DioException {
      return (
        state: UpdateState.unreachable,
        release: null,
        owner: AppVersion.owner,
      );
    }
  }

  static Future<bool> matches(File file, String expected) async =>
      (await sha256.bind(file.openRead()).first).toString() == expected;

  /// Descarrega, confirma o SHA-256 e abre o instalador. Devolve o erro, ou `null`.
  static Future<String?> downloadAndInstall(
    Release release,
    void Function(double progress) onProgress,
  ) async {
    final folder = Directory('${(await getTemporaryDirectory()).path}/updates');
    // Só fica o instalador desta vez.
    if (folder.existsSync()) folder.deleteSync(recursive: true);
    folder.createSync(recursive: true);
    final file = File('${folder.path}/${release.path.split('/').last}');
    try {
      await _client().download(
        release.path,
        file.path,
        onReceiveProgress: (done, total) {
          final size = total > 0 ? total : release.size;
          if (size > 0) onProgress((done / size).clamp(0, 1));
        },
      );
    } on DioException {
      return 'Não foi possível descarregar. Verifica a ligação e tenta de novo.';
    }
    if (!await matches(file, release.sha256)) {
      file.deleteSync();
      return 'O ficheiro descarregado não coincide com o do servidor e foi apagado.';
    }
    final result = await OpenFilex.open(
      file.path,
      type: 'application/vnd.android.package-archive',
    );
    return result.type == ResultType.done
        ? null
        : 'Autoriza a FLW Downloader a instalar aplicações e tenta de novo.';
  }
}
