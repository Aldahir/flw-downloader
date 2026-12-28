import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/gradient_button.dart';
import 'contact_view.dart';

/// Ajuda e perguntas frequentes.
class HelpView extends StatelessWidget {
  const HelpView({super.key});

  static const _faq = [
    (
      'Como descarrego um vídeo ou áudio?',
      'Cola o link no ecrã inicial, escolhe vídeo ou MP3 e a qualidade. Primeiro o servidor converte o ficheiro; depois é descarregado para o telemóvel, com velocidade e tempo em falta.'
    ),
    (
      'Onde ficam os meus ficheiros?',
      'No telemóvel, visíveis no separador Downloads. Cada conta vê apenas os seus.'
    ),
    (
      'Como leio um código QR?',
      'Em Serviços › Ler QR Code, usa a câmara ou escolhe uma imagem da galeria.'
    ),
    (
      'A transcrição precisa de internet?',
      'Só para descarregar o modelo Whisper (cerca de 142 MB) da primeira vez. Depois corre no telemóvel.'
    ),
    (
      'Esqueci-me da palavra-passe.',
      'No ecrã de início de sessão toca em "Esqueci a palavra-passe". Recebes um código de 6 algarismos, válido durante 15 minutos.'
    ),
    (
      'Como pago um plano?',
      'Em Planos e preços faz o pedido, paga por Multicaixa ou transferência com a referência indicada e envia o comprovativo. A ativação é confirmada por uma pessoa.'
    ),
    (
      'A app não liga ao servidor.',
      'Confirma que o telemóvel está na mesma rede Wi-Fi do computador que corre a API e que o endereço em Definições está certo.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            const VidSnapAppBar(
              title: 'Ajuda e FAQs',
              trailing: SizedBox(width: 38),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  for (final (question, answer) in _faq)
                    Card(
                      color: AppColors.surfaceOf(context),
                      elevation: 0,
                      child: ExpansionTile(
                        shape: const Border(),
                        title: Text(question,
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700)),
                        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        children: [Text(answer)],
                      ),
                    ),
                  const SizedBox(height: AppSpacing.lg),
                  GradientButton(
                    label: 'Falar connosco',
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ContactView()),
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
