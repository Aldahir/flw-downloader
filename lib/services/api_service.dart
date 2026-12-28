import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import '../controllers/app_settings_controller.dart';

/// Dio client configured for the live FLW Media API (Flask) on port 1066.
/// Automatically attaches the saved Bearer JWT apiKey on protected routes.
typedef ActionResult = ({bool ok, String message});

typedef AuthResult = ({
  bool ok,
  String message,
  String? userId,
  String? accessToken,
  String? tokenId,
  String? expiresAt,
  String? name,
  String? email,
});

class ApiService {
  ApiService._();

  static final ApiService instance = ApiService._();

  /// Direct URL for downloading/streaming a finished job file from Flask.
  String fileUrlForJob(String jobId) =>
      '${AppSettingsController.instance.apiBaseUrl}/api/file/$jobId';

  Map<String, String> get authHeaders {
    final token = AppSettingsController.instance.apiKey;
    return token.isNotEmpty ? {'Authorization': 'Bearer $token'} : {};
  }

  Dio _client({
    ResponseType responseType = ResponseType.json,
    bool includeAuth = true,
  }) {
    final token = AppSettingsController.instance.apiKey;
    final dio = Dio(
      BaseOptions(
        baseUrl: AppSettingsController.instance.apiBaseUrl,
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 25),
        responseType: responseType,
        headers: {
          if (responseType == ResponseType.json) 'Accept': 'application/json',
          if (includeAuth && token.isNotEmpty) 'Authorization': 'Bearer $token',
          'X-FLW-Platform': Platform.operatingSystem,
        },
      ),
    );
    if (includeAuth && token.isNotEmpty) {
      dio.interceptors.add(
        InterceptorsWrapper(
          onError: (e, handler) {
            // Chave revogada ou expirada: volta ao ecrã de entrada.
            final settings = AppSettingsController.instance;
            if (e.response?.statusCode == 401 && settings.apiKey == token) {
              settings.signOut();
            }
            handler.next(e);
          },
        ),
      );
    }
    return dio;
  }

  /// Checks connectivity via GET /api/health.
  Future<({bool ok, String message, int? statusCode})> ping() async {
    final dio = _client(includeAuth: false);
    try {
      final res = await dio.get<Map<String, dynamic>>('/api/health');
      final data = res.data;
      final db = data?['database']?.toString();
      final status = data?['status']?.toString() ?? 'ok';
      return (
        ok: status == 'ok',
        message: db != null
            ? 'API OK (${dio.options.baseUrl}) · BD: $db'
            : 'Ligação OK (${dio.options.baseUrl})',
        statusCode: res.statusCode,
      );
    } on DioException catch (e) {
      if (e.response != null) {
        return (
          ok: false,
          message:
              'Servidor respondeu HTTP ${e.response?.statusCode} em ${dio.options.baseUrl}',
          statusCode: e.response?.statusCode,
        );
      }
      return (
        ok: false,
        message:
            'Sem ligação a ${dio.options.baseUrl}. Verifica a ligação à Internet e o endereço do servidor.',
        statusCode: null,
      );
    }
  }

  Future<AuthResult> login({
    required String email,
    required String password,
    String label = 'FlowDownloader App',
  }) =>
      _authenticate('/api/auth/login', {
        'email': email.trim(),
        'password': password,
        'label': label,
      });

  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
  }) =>
      _authenticate('/api/auth/register', {
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
      });

  Future<AuthResult> _authenticate(
    String path,
    Map<String, dynamic> body,
  ) async {
    AuthResult failure(String message) => (
          ok: false,
          message: message,
          userId: null,
          accessToken: null,
          tokenId: null,
          expiresAt: null,
          name: null,
          email: null,
        );
    try {
      final res = await _client(includeAuth: false)
          .post<Map<String, dynamic>>(path, data: body);
      final data = res.data ?? const {};
      final user = data['user'] is Map ? data['user'] as Map : const {};
      final token = data['access_token']?.toString();
      final userId = user['id']?.toString();
      if (token == null || token.isEmpty || userId == null) {
        return failure('Resposta inesperada do servidor.');
      }
      return (
        ok: true,
        message: 'Sessão iniciada.',
        userId: userId,
        accessToken: token,
        tokenId: data['token_id']?.toString(),
        expiresAt: data['expires_at']?.toString(),
        name: user['name']?.toString(),
        email: user['email']?.toString(),
      );
    } on DioException catch (e) {
      return failure(_extractError(e));
    }
  }

  Future<ActionResult> _action(Future<Response<dynamic>> Function() call) async {
    try {
      final res = await call();
      final data = res.data is Map ? res.data as Map : const {};
      return (ok: true, message: (data['message'] ?? '').toString());
    } on DioException catch (e) {
      return (ok: false, message: _extractError(e));
    }
  }

  /// Leitura simples; `null` quando não há ligação ou o pedido é recusado.
  Future<Map<String, dynamic>?> getJson(String path) async {
    try {
      final res = await _client().get<Map<String, dynamic>>(path);
      return res.data;
    } on DioException {
      return null;
    }
  }

  /// Envio sem resposta a mostrar (métricas, avisos lidos, cliques).
  Future<bool> postJson(String path, Map<String, dynamic> body) async =>
      (await _action(() => _client().post<dynamic>(path, data: body))).ok;

  Future<ActionResult> saveQuestions(
          String password, List<Map<String, dynamic>> items) =>
      _action(() => _client().put<dynamic>('/api/account/questions',
          data: {'password': password, 'items': items}));

  Future<ActionResult> updateMe(
          {required String name, required String email, String? password}) =>
      _action(() => _client().put<dynamic>('/api/auth/me', data: {
            'name': name,
            'email': email,
            if (password != null) 'password': password,
          }));

  Future<ActionResult> changePassword(String current, String next) =>
      _action(() => _client().post<dynamic>('/api/auth/password',
          data: {'current_password': current, 'new_password': next}));

  Future<ActionResult> deleteMe(String password) => _action(() => _client()
      .delete<dynamic>('/api/auth/me', data: {'password': password}));

  /// Pede um código de reposição por email (não exige sessão).
  /// A recuperação por SMS só aparece quando o servidor a tem configurada.
  Future<bool> recoverySmsAvailable() async {
    try {
      final res = await _client(includeAuth: false)
          .get<dynamic>('/api/auth/recover');
      return res.data is Map && res.data['sms'] == true;
    } on DioException {
      return false;
    }
  }

  Future<({bool ok, String message, bool emailConfigured})> forgotPassword(
      String email,
      {bool sms = false}) async {
    try {
      final res = await _client(includeAuth: false).post<dynamic>(
          '/api/auth/forgot-password',
          data: {'email': email.trim(), 'channel': sms ? 'sms' : 'email'});
      final data = res.data is Map ? res.data as Map : const {};
      return (
        ok: true,
        message: (data['message'] ?? '').toString(),
        emailConfigured: data['email_configured'] != false,
      );
    } on DioException catch (e) {
      return (ok: false, message: _extractError(e), emailConfigured: true);
    }
  }

  /// Troca o código por uma autorização de uso único para mudar a palavra-passe.
  Future<({String? token, String message})> verifyResetCode(
      String email, String code) async {
    try {
      final res = await _client(includeAuth: false).post<dynamic>(
          '/api/auth/verify-reset-code',
          data: {'email': email.trim(), 'code': code});
      return (token: (res.data as Map)['token'].toString(), message: '');
    } on DioException catch (e) {
      return (token: null, message: _extractError(e));
    }
  }

  Future<ActionResult> resetPassword({
    required String token,
    required String password,
  }) =>
      _action(() => _client(includeAuth: false).post<dynamic>(
          '/api/auth/reset-password',
          data: {'token': token, 'password': password}));

  Future<Uint8List?> fetchAvatar() async {
    try {
      final res = await _client(responseType: ResponseType.bytes)
          .get<List<int>>('/api/auth/me/avatar');
      final data = res.data;
      return data == null ? null : Uint8List.fromList(data);
    } on DioException {
      return null;
    }
  }

  Future<ActionResult> deleteAvatar() =>
      _action(() => _client().delete<dynamic>('/api/auth/me/avatar'));

  Future<ActionResult> uploadAvatar(String path) => _action(() async =>
      _client().post<dynamic>('/api/auth/me/avatar',
          data: FormData.fromMap(
              {'file': await MultipartFile.fromFile(path)})));

  Future<Map<String, dynamic>?> billing() async {
    try {
      final res = await _client().get<Map<String, dynamic>>('/api/billing');
      return res.data;
    } on DioException {
      return null;
    }
  }

  Future<ActionResult> requestPlan(String plan) => _action(() => _client()
      .post<dynamic>('/api/billing/payments', data: {'plan': plan}));

  Future<ActionResult> uploadProof(String requestId, String path) =>
      _action(() async => _client().post<dynamic>(
          '/api/billing/payments/$requestId/proof',
          data: FormData.fromMap(
              {'file': await MultipartFile.fromFile(path)})));

  Future<ActionResult> logout() =>
      _action(() => _client().post<dynamic>('/api/auth/logout'));

  /// Apaga (ou cancela) um job do próprio utilizador no servidor.
  /// Apaga o ficheiro do servidor depois de guardado no telemóvel. Se falhar,
  /// a limpeza automática do servidor trata dele.
  Future<ActionResult> releaseFile(String jobId) => _action(
      () => _client().post<dynamic>('/api/videos/$jobId/release'));

  Future<ActionResult> deleteJob(String jobId) =>
      _action(() => _client().delete<dynamic>('/api/videos/$jobId'));

  /// Histórico do utilizador autenticado.
  Future<List<Map<String, dynamic>>> listJobs() async {
    try {
      final res = await _client().get<dynamic>('/api/v1/videos');
      final list = res.data is Map ? res.data['videos'] : null;
      return list is List
          ? list.whereType<Map<String, dynamic>>().toList()
          : const [];
    } on DioException {
      return const [];
    }
  }

  Future<String?> exportAccountData() async {
    try {
      final res = await _client(responseType: ResponseType.plain)
          .get<String>('/api/account/export');
      return res.data;
    } on DioException {
      return null;
    }
  }

  /// Lists active API keys for the signed-in user via GET /api/auth/keys.
  Future<List<Map<String, dynamic>>> listKeys() async {
    try {
      final res = await _client().get<Map<String, dynamic>>('/api/auth/keys');
      final list = res.data?['keys'];
      if (list is List) {
        return list.whereType<Map<String, dynamic>>().toList();
      }
      return const [];
    } on DioException {
      return const [];
    }
  }

  /// Fetches video/audio metadata via POST /api/info (requires Bearer JWT).
  Future<({Map<String, dynamic>? data, String? error})> fetchMediaInfo(
    String url,
  ) async {
    try {
      final res = await _client().post<Map<String, dynamic>>(
        '/api/info',
        data: {'url': url.trim()},
        // A extração de metadados pode demorar.
        options: Options(receiveTimeout: const Duration(seconds: 90)),
      );
      return (data: res.data, error: null);
    } on DioException catch (e) {
      return (data: null, error: _extractError(e));
    }
  }

  /// Pede ao servidor o MP3 de um download. Se ele já não tiver o original,
  /// envia-se o ficheiro guardado no telemóvel.
  Future<({String? jobId, String message})> convertToMp3({
    required String jobId,
    String? localPath,
  }) async {
    String? idOf(Response<dynamic> res) =>
        res.data is Map ? res.data['job_id']?.toString() : null;
    try {
      try {
        final res = await _client()
            .post<dynamic>('/api/convert/mp3', data: {'job_id': jobId});
        return (jobId: idOf(res), message: '');
      } on DioException catch (e) {
        if (e.response?.statusCode != 404 ||
            localPath == null ||
            !await File(localPath).exists()) {
          rethrow;
        }
      }
      final name = localPath.split('/').last.replaceFirst(
          RegExp('^${RegExp.escape(jobId.length > 8 ? jobId.substring(0, 8) : jobId)}_'),
          '');
      final res = await _client().post<dynamic>(
        '/api/convert/mp3',
        data: FormData.fromMap({
          'file': await MultipartFile.fromFile(localPath, filename: name),
        }),
        options: Options(
          sendTimeout: const Duration(minutes: 10),
          receiveTimeout: const Duration(minutes: 2),
        ),
      );
      return (jobId: idOf(res), message: '');
    } on DioException catch (e) {
      return (jobId: null, message: _extractError(e));
    }
  }

  /// Starts a download job via POST /api/download (requires Bearer JWT).
  Future<({bool ok, String message, String? jobId})> startDownload({
    required String url,
    required String kind, // 'video' or 'audio'
    int? height,
    String? formatId,
  }) async {
    final payload = <String, dynamic>{
      'url': url.trim(),
      'mode': kind,
      if (formatId != null && formatId.isNotEmpty) 'format_id': formatId,
      if (height != null && kind == 'video') 'height': height,
    };
    try {
      final res = await _client().post<dynamic>('/api/download', data: payload);
      final id = res.data is Map
          ? (res.data['job_id'] ?? res.data['id'])?.toString()
          : null;
      return (
        ok: true,
        message: 'Download iniciado.',
        jobId: id,
      );
    } on DioException catch (e) {
      return (
        ok: false,
        message: _extractError(e),
        jobId: null,
      );
    }
  }

  /// Polls download progress via GET /api/progress/<job_id>.
  Future<Map<String, dynamic>?> fetchProgress(String jobId) async {
    final res = await fetchProgressResult(jobId);
    return res.data;
  }

  /// Polls download progress returning both JSON payload and HTTP status code
  /// so callers can stop polling immediately on 401 (Unauthorized) or 404 (Not Found).
  Future<({Map<String, dynamic>? data, int? statusCode})> fetchProgressResult(
    String jobId,
  ) async {
    try {
      final res =
          await _client().get<Map<String, dynamic>>('/api/progress/$jobId');
      return (data: res.data, statusCode: res.statusCode);
    } on DioException catch (e) {
      return (data: null, statusCode: e.response?.statusCode);
    }
  }

  /// Downloads a finished file from GET /api/file/<job_id> into app documents.
  Future<({bool ok, String? localPath, double sizeMb, String? error})>
      downloadFileToDevice({
    required String jobId,
    required String suggestedFilename,
    void Function(int received, int total)? onReceiveProgress,
  }) async {
    try {
      final baseDir = await getApplicationDocumentsDirectory();
      final userId = AppSettingsController.instance.userId;
      final saveDir = Directory('${baseDir.path}/FlowDownloader/$userId');
      if (!await saveDir.exists()) {
        await saveDir.create(recursive: true);
      }
      final safeName = suggestedFilename
          .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_')
          .trim();
      final shortId = jobId.length > 8 ? jobId.substring(0, 8) : jobId;
      final filePath =
          '${saveDir.path}/${shortId}_${safeName.isEmpty ? 'flw.mp4' : safeName}';

      await _client().download(
        '/api/file/$jobId',
        filePath,
        onReceiveProgress: onReceiveProgress,
        options: Options(
          receiveTimeout: const Duration(minutes: 10),
          headers: authHeaders,
        ),
      );

      final file = File(filePath);
      final sizeBytes = await file.exists() ? await file.length() : 0;
      return (
        ok: sizeBytes > 0,
        localPath: filePath,
        sizeMb: sizeBytes / (1024 * 1024),
        error: sizeBytes > 0 ? null : 'O servidor enviou um ficheiro vazio.',
      );
    } on DioException catch (e) {
      return (
        ok: false,
        localPath: null,
        sizeMb: 0.0,
        error: _extractError(e),
      );
    } catch (e) {
      return (
        ok: false,
        localPath: null,
        sizeMb: 0.0,
        error: 'Erro ao guardar ficheiro: $e',
      );
    }
  }

  /// Calls GET /api/qrcode?url=...&format=png (requires Bearer JWT).
  /// Note: PNG requires qrcode[png] or qrcode[pil] installed on the Flask server.
  Future<Uint8List?> createQrPng({
    required String data,
  }) async {
    try {
      final res =
          await _client(responseType: ResponseType.bytes).get<List<int>>(
        '/api/qrcode',
        queryParameters: {
          'url': data.trim(),
          'format': 'png',
        },
      );
      if (res.data != null && res.data!.isNotEmpty) {
        return Uint8List.fromList(res.data!);
      }
      return null;
    } on DioException {
      return null;
    }
  }

  /// Calls GET /api/qrcode?url=...&format=svg (requires Bearer JWT).
  Future<String?> createQrSvg({required String data}) async {
    try {
      final res = await _client(responseType: ResponseType.plain).get<String>(
        '/api/qrcode',
        queryParameters: {
          'url': data.trim(),
          'format': 'svg',
        },
      );
      return res.data;
    } on DioException {
      return null;
    }
  }

  /// Sends a contact / complaint / refund request to /api/contact.
  Future<({String? id, String? error})> sendContact({
    required String kind,
    required String name,
    required String email,
    required String subject,
    required String message,
  }) async {
    try {
      final res = await _client().post<Map<String, dynamic>>(
        '/api/contact',
        data: {
          'kind': kind,
          'name': name,
          'email': email,
          'subject': subject,
          'message': message,
        },
      );
      return (id: res.data?['id']?.toString(), error: null);
    } on DioException catch (e) {
      return (id: null, error: _extractError(e));
    }
  }

  String _extractError(DioException e) {
    final data = e.response?.data;
    if (data is Map) {
      final err = data['error'];
      if (err is Map && err['message'] != null) {
        return err['message'].toString();
      }
      if (err is String && err.isNotEmpty) return err;
      if (data['message'] != null) return data['message'].toString();
    }
    if (e.response?.statusCode == 401) {
      return 'Sem autenticação ou chave inválida. Faz login novamente.';
    }
    return 'Sem ligação ao servidor. Verifica a Internet e tenta de novo.';
  }
}

