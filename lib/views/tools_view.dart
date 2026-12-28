import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../controllers/app_settings_controller.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import 'api_docs_view.dart';
import 'contact_view.dart';
import 'plans_view.dart';
import 'qr_generator_view.dart';
import 'qr_reader_view.dart';
import 'transcribe_view.dart';

/// Tools hub view recreated from the repo (web/js/pages/tools.js).
class ToolsView extends StatelessWidget {
  const ToolsView({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppSettingsController.instance;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final tools = [
          (
            Icons.edit_note_rounded,
            'Transcrição Manual',
            'Transcreve 10 músicas/vídeos e ganha 2 000 Kz (${controller.transcribedCount}/10)',
            '2 000 Kz',
            () => const TranscribeView(),
          ),
          (
            Icons.qr_code_2_rounded,
            'Códigos QR',
            'Gera QR de link, Wi-Fi, WhatsApp, contacto e mais',
            null,
            () => const QrGeneratorView(),
          ),
          (
            Icons.qr_code_scanner_rounded,
            'Leitor de QR',
            'Lê códigos pela câmara ou de uma imagem',
            null,
            () => const QrReaderView(),
          ),
          if (kDebugMode) (
            Icons.api_rounded,
            'Servidor da API',
            'Testa a ligação local e consulta os endpoints v1',
            '1066',
            () => const ApiDocsView(),
          ),
          (
            Icons.workspace_premium_outlined,
            'Planos e Preços',
            'Gratuito, Pro Base, Plus e Max em Kwanzas',
            null,
            () => const PlansView(),
          ),
          (
            Icons.support_agent_rounded,
            'Contacto e Reclamações',
            'Envia dúvidas, reclamações ou pedidos de reembolso',
            null,
            () => const ContactView(),
          ),
        ];

        return Scaffold(
          backgroundColor: AppColors.bgOf(context),
          body: SafeArea(
            child: Column(
              children: [
                const VidSnapAppBar(
                  title: 'Ferramentas',
                  trailing: SizedBox(width: 38),
                ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.xs,
                      AppSpacing.lg,
                      AppSpacing.xxl,
                    ),
                    itemCount: tools.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.md),
                    itemBuilder: (context, i) {
                      final t = tools[i];
                      return Material(
                        color: AppColors.surfaceOf(context),
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => t.$5()),
                          ),
                          child: Container(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(AppRadius.lg),
                              border: Border.all(
                                color: AppColors.borderOf(context),
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceTintOf(context),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    t.$1,
                                    color: AppColors.accentTextOf(context),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              t.$2,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    AppColors.textOf(context),
                                              ),
                                            ),
                                          ),
                                          if (t.$4 != null) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: AppColors.accent,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                  AppRadius.pill,
                                                ),
                                              ),
                                              child: Text(
                                                t.$4!,
                                                style: const TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        t.$3,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.mutedOf(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.chevron_right_rounded),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
