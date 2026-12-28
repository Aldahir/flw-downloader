import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';

enum LegalDocType { terms, privacy, copyright }

/// View displaying the exact Terms of Use, Privacy Policy, and Refund/Cancellation Policy
/// extracted from the flw-downloader repository (web/js/pages/terms.js, privacy.js, refunds.js).
/// Updated: 30 de novembro de 2026.
class LegalView extends StatelessWidget {
  const LegalView({
    super.key,
    required this.docType,
  });

  final LegalDocType docType;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final title = switch (docType) {
      LegalDocType.terms => s.termsTitle,
      LegalDocType.privacy => s.privacyTitle,
      LegalDocType.copyright => 'Cancelamento e Reembolso',
    };

    final sections = _sectionsFor(docType);

    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            VidSnapAppBar(title: title, trailing: const SizedBox(width: 38)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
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
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'FLW Downloader',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.accentTextOf(context),
                              ),
                            ),
                            Text(
                              '30 nov 2026',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.mutedOf(context),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        ...sections.map(
                          (sec) => Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  sec.$1,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textOf(context),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  sec.$2,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.5,
                                    color: AppColors.mutedOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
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

  List<(String, String)> _sectionsFor(LegalDocType type) {
    return switch (type) {
      LegalDocType.terms => const [
          (
            '1. O serviço',
            'O FLW Downloader permite descarregar vídeo e áudio de sites públicos, reproduzir ficheiros, gerar e ler códigos QR e, no plano Pro, transcrever, traduzir e legendar vídeos. Há um plano gratuito e planos Pro pagos (Base, Plus e Max).'
          ),
          (
            '2. Conta',
            'Podes usar as funções gratuitas sem conta. Para comprar um plano Pro ou usar funções Pro precisas de uma conta com um email válido, ativada por código. Uma conta não ativada é apagada ao fim de 7 dias. És responsável pela tua palavra-passe e pelo que é feito com a tua conta.'
          ),
          (
            '3. Plano gratuito: limites',
            '• 5 downloads por dia (meia-noite a meia-noite, hora de Luanda).\n• Apenas 1 desses 5 pode ser em qualidade máxima (acima de 720p). MP3 nunca conta como qualidade máxima.\n• Playlists no plano gratuito são sempre até 720p.\n• Ficheiros ficam disponíveis 60 minutos e depois são apagados automaticamente.\n• Downloads que falhem ou sejam cancelados não contam.'
          ),
          (
            '4. Funções Pro',
            'Os planos Pro (Base 4 000 Kz, Plus 7 000 Kz e Max 10 000 Kz / 30 dias) incluem downloads sem limite diário e na qualidade máxima, transcrição automática (Whisper), tradução para inglês, edição/aprovação de legendas (FFmpeg/Remotion), mais armazenamento (5 GB a 30 GB), validade de 30 a 60 dias, fila prioritária e quotas maiores na API.'
          ),
          (
            '5. Transcrição, tradução e legendas',
            'A transcrição e a tradução são feitas por IA e podem ter erros. O resultado aparece primeiro só para revisão e nada é gravado no vídeo sem a tua aprovação explícita.'
          ),
          (
            '6. Pagamentos',
            'Preços em Kwanzas (Kz) por 30 dias a partir da ativação. Pagamento por Multicaixa Express / ATM (Entidade e Referência) ou transferência bancária (IBAN). Os planos não renovam sozinhos e não guardamos dados de cartão ou conta bancária.'
          ),
          (
            '7. Conteúdo e direitos de autor',
            'Só podes descarregar conteúdo que tens o direito de guardar (próprio, com licença que o permita, ou para uso pessoal onde a lei o permite). Não uses o serviço para contornar proteções técnicas nem redistribuir obras de terceiros sem autorização.'
          ),
          (
            '8. Dados pessoais e alterações',
            'Recolhemos apenas o necessário (nome, email, palavra-passe cifrada com scrypt, definições e histórico). Na base de dados guardamos só uma impressão cifrada do IP (HMAC). Podes pedir para apagar a conta em O meu perfil › Segurança. Tratamos os dados de acordo com a legislação angolana (Lei n.º 22/11).'
          ),
        ],
      LegalDocType.privacy => const [
          (
            '1. Minimização de dados',
            'Recolhemos apenas o necessário: nome, email, palavra-passe (hash scrypt), telefone opcional (pagamentos e SMS de recuperação), foto opcional, definições, códigos QR dinâmicos e chaves de API (só hash).'
          ),
          (
            '2. Histórico, IP e prazos',
            'Sessões duram 30 dias; inícios de sessão até 12 meses; ficheiros do plano gratuito 60 min (30 a 60 dias nos planos Pro); códigos de ativação/recuperação 10 a 30 minutos; contas não ativadas 7 dias. Na base de dados não guardamos o IP em claro — apenas uma impressão cifrada HMAC.'
          ),
          (
            '3. Partilha',
            'Não vendemos nem partilhamos os teus dados com terceiros para fins comerciais. Apenas as plataformas de origem, eventual serviço de email/SMS (quando solicitado) e autoridades quando exigido por lei recebem os dados estritamente necessários.'
          ),
          (
            '4. Os teus direitos (Lei n.º 22/11 — Angola)',
            '• Acesso e portabilidade: em O meu perfil › Segurança › “Pedir os meus dados”.\n• Retificação: altera o nome e telefone no teu perfil.\n• Apagamento: em O meu perfil › Segurança › “Deletar conta” (desativação imediata).\n• Reclamação: podes apresentar queixa à Agência de Proteção de Dados (APD) de Angola.'
          ),
          (
            '5. Segurança e menores',
            'Ligações cifradas (HTTPS), palavras-passe com scrypt e bloqueio progressivo após 8 tentativas falhadas (15 min, 30 min, 1 h, 1 dia). Serviço não destinado a menores de 16 anos sem autorização parental.'
          ),
        ],
      LegalDocType.copyright => const [
          (
            '1. Antes de pagares',
            'No checkout vês o resumo e decides se continuas. Enquanto o pedido estiver “por aprovar”, podes cancelá-lo em O meu perfil › Subscrição sem qualquer custo.'
          ),
          (
            '2. Depois de pagares',
            'O plano é ativado após confirmação do comprovativo e dura 30 dias. Os planos não renovam sozinhos: não há cobranças futuras automáticas.'
          ),
          (
            '3. Reembolsos',
            'Se pagaste e o plano não foi ativado, ou pagaste a mais/em duplicado, devolvemos a diferença por transferência para o IBAN indicado. Respondemos no prazo máximo de 10 dias úteis.'
          ),
          (
            '4. Direitos do consumidor',
            'Esta política não limita os direitos conferidos pela legislação angolana de defesa do consumidor (Lei n.º 15/03, de 22 de julho).'
          ),
        ],
    };
  }
}
