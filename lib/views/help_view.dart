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
      'Cola o link no ecrã inicial, escolhe Vídeo MP4 ou Áudio MP3 e a qualidade. O servidor prepara o ficheiro e depois ele é guardado no telemóvel. O progresso aparece no separador Progresso.'
    ),
    (
      'Onde ficam os meus ficheiros?',
      'No telemóvel, no separador Downloads. Cada conta vê apenas os seus.'
    ),
    (
      'Porque não consigo descarregar um link?',
      'Alguns sites não são suportados ou protegem o conteúdo (por exemplo, o Spotify). Conteúdo privado ou que exige iniciar sessão também pode falhar. No plano gratuito há um limite de 5 downloads por dia.'
    ),
    (
      'O vídeo continua quando saio da aplicação?',
      'O som continua, com controlos nas notificações. Quando voltas, o vídeo retoma no mesmo ponto.'
    ),
    (
      'Como leio um código QR?',
      'Toca em "Scan QR Code" no ecrã inicial e usa a câmara ou escolhe uma imagem da galeria.'
    ),
    (
      'A transcrição precisa de Internet?',
      'Só para descarregar o modelo (cerca de 142 MB) da primeira vez. Depois corre no telemóvel.'
    ),
    (
      'Esqueci-me da palavra-passe.',
      'No ecrã de início de sessão toca em "Esqueci a palavra-passe". Recebes por email um código de 6 algarismos, válido durante 15 minutos.'
    ),
    (
      'Como pago um plano?',
      'Em Planos e preços faz o pedido, paga por Multicaixa ou transferência com a referência indicada e envia o comprovativo. A ativação é confirmada por uma pessoa.'
    ),
    (
      'A aplicação não liga ao servidor.',
      'Verifica a tua ligação à Internet e tenta de novo daí a uns minutos. Se continuar, fala connosco.'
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
