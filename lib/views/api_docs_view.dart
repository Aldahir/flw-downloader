import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../services/api_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/gradient_button.dart';

/// API Docs & Local Connection Tester (port 1066) recreated from web/js/pages/api.js.
class ApiDocsView extends StatefulWidget {
  const ApiDocsView({super.key});

  @override
  State<ApiDocsView> createState() => _ApiDocsViewState();
}

class _ApiDocsViewState extends State<ApiDocsView> {
  late TextEditingController _urlController;
  bool _testing = false;
  String? _statusMessage;
  bool _statusOk = false;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(
      text: AppSettingsController.instance.apiBaseUrl,
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _testConnection() async {
    await AppSettingsController.instance.setApiBaseUrl(_urlController.text);
    setState(() {
      _testing = true;
      _statusMessage = null;
    });
    final res = await ApiService.instance.ping();
    if (!mounted) return;
    setState(() {
      _testing = false;
      _statusOk = res.ok;
      _statusMessage = res.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final endpoints = const [
      ('GET', '/api/health', 'Estado da API, BD, FFmpeg e cookies'),
      ('POST', '/api/auth/login', 'Autenticar e gerar Bearer JWT (1 ano)'),
      ('POST', '/api/auth/register', 'Criar conta e emitir Bearer JWT'),
      ('GET', '/api/auth/keys', 'Listar chaves de API ativas da conta'),
      ('POST', '/api/info', 'Obter metadados e format_id disponíveis'),
      ('POST', '/api/download', 'Iniciar download (mode: video | audio)'),
      ('GET', '/api/progress/:id', 'Consultar progresso do job'),
      ('GET', '/api/qrcode?url=...&format=svg', 'Gerar QR Code (svg ou png)'),
    ];

    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            const VidSnapAppBar(
              title: 'Servidor da API',
              trailing: SizedBox(width: 38),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xs,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceOf(context),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: AppColors.borderOf(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Servidor de teste',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textOf(context),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        TextField(
                          controller: _urlController,
                          decoration: InputDecoration(
                            labelText: 'Base URL',
                            prefixIcon: const Icon(Icons.dns_outlined),
                            filled: true,
                            fillColor: AppColors.bgOf(context),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        GradientButton(
                          label: _testing ? 'A testar...' : 'Testar ligação',
                          height: 46,
                          icon: Icons.wifi_tethering_rounded,
                          onPressed: _testing ? null : _testConnection,
                        ),
                        if (_statusMessage != null) ...[
                          const SizedBox(height: AppSpacing.md),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _statusOk
                                  ? AppColors.successBg
                                  : AppColors.dangerBg,
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                            ),
                            child: Text(
                              _statusMessage!,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: _statusOk
                                    ? AppColors.success
                                    : AppColors.danger,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Endpoints principais',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textOf(context),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  ...endpoints.map(
                    (ep) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceOf(context),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border:
                              Border.all(color: AppColors.borderOf(context)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceTintOf(context),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                ep.$1,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.accentTextOf(context),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    ep.$2,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textOf(context),
                                    ),
                                  ),
                                  Text(
                                    ep.$3,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.mutedOf(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
