import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';

enum LegalDocType { terms, privacy, copyright }

/// Termos, privacidade e reembolsos. Têm de descrever o que a app faz de facto.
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
                              '28 dez 2026',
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
            'O FLW Downloader permite descarregar vídeo e áudio de páginas públicas, reproduzi-los, criar listas de reprodução, gerar e ler códigos QR e transcrever ficheiros no telemóvel. Há um plano gratuito e planos Pro pagos (Base, Plus e Max).'
          ),
          (
            '2. Conta',
            'Para usar a aplicação precisas de uma conta com um email válido. És responsável pela tua palavra-passe e pelo que é feito com a tua conta.'
          ),
          (
            '3. Plano gratuito',
            '• 5 downloads por dia (hora de Luanda).\n• Só 1 desses 5 pode ser em qualidade máxima (acima de 720p).\n• Playlists de sites externos são só para planos Pro.\n• 1 GB de espaço no servidor.\n• O ficheiro fica no servidor até 60 minutos, ou até ser guardado no teu telemóvel.\n• Downloads que falhem ou que canceles não contam.'
          ),
          (
            '4. Planos Pro',
            'Pro Base (4 000 Kz), Plus (7 000 Kz) e Max (10 000 Kz), por 30 dias: downloads sem limite diário na qualidade máxima, playlists, 5, 15 ou 30 GB no servidor, ficheiros disponíveis 30 ou 60 dias e prioridade na fila.'
          ),
          (
            '5. Transcrição e prémio',
            'A transcrição automática é feita por IA no próprio telemóvel e pode ter erros. O prémio de 2 000 Kz por 10 transcrições é pago depois de validado por uma pessoa; transcrições sem conteúdo válido podem ser recusadas.'
          ),
          (
            '6. Pagamentos',
            'Preços em Kwanzas (Kz) por 30 dias a partir da ativação. Pagamento por Multicaixa ou transferência bancária, com envio do comprovativo. Os planos não renovam sozinhos.'
          ),
          (
            '7. Conteúdo e direitos de autor',
            'Só podes descarregar conteúdo que tens o direito de guardar (próprio, com licença que o permita, ou para uso pessoal onde a lei o permite). Não uses o serviço para contornar proteções técnicas nem redistribuas obras de terceiros sem autorização. Conteúdo protegido por DRM não é descarregado.'
          ),
          (
            '8. Dados pessoais',
            'Os teus dados são tratados de acordo com a Política de Privacidade e a legislação angolana (Lei n.º 22/11).'
          ),
        ],
      LegalDocType.privacy => const [
          (
            '1. O que recolhemos',
            'Nome, email, palavra-passe (guardada apenas como hash), foto de perfil se a adicionares, histórico de downloads, mensagens que nos envias e, nos pagamentos, o comprovativo. O texto das transcrições fica no teu telemóvel. Contamos também, de forma coletiva, que ecrãs e definições são usados e em que plataforma, para melhorar a app. Se definires perguntas de segurança, as respostas são guardadas cifradas.'
          ),
          (
            '2. Prazos',
            'A sessão neste telemóvel dura até 1 ano ou até a terminares. Os ficheiros descarregados saem do servidor quando são guardados no telemóvel ou no fim do prazo do plano (60 minutos no gratuito, 30 ou 60 dias no Pro). O servidor mantém registos técnicos de erros.'
          ),
          (
            '3. Partilha',
            'Não vendemos os teus dados. Só recebem o estritamente necessário as plataformas de onde descarregas, o serviço que envia os nossos emails e as autoridades quando a lei o exigir.'
          ),
          (
            '4. Os teus direitos (Lei n.º 22/11)',
            '• Acesso e portabilidade: O meu perfil › Conta e Segurança › “Pedir os meus dados”.\n• Retificação: altera o nome e o email no mesmo ecrã.\n• Apagamento: “Eliminar conta”, no mesmo ecrã.\n• Reclamação: podes apresentar queixa à Agência de Proteção de Dados (APD) de Angola.'
          ),
          (
            '5. Segurança e menores',
            'As ligações são cifradas (HTTPS) e as tentativas de início de sessão são limitadas. O serviço não se destina a menores de 16 anos sem autorização parental.'
          ),
        ],
      LegalDocType.copyright => const [
          (
            '1. Antes de pagares',
            'O pedido só ativa um plano depois de o comprovativo ser confirmado. Se ainda não pagaste, não há nada a devolver; para anular o pedido, fala connosco.'
          ),
          (
            '2. Depois de pagares',
            'O plano é ativado após a confirmação e dura 30 dias. Não há cobranças automáticas.'
          ),
          (
            '3. Reembolsos',
            'Se pagaste e o plano não foi ativado, ou pagaste a mais ou em duplicado, devolvemos a diferença por transferência. Respondemos no prazo máximo de 10 dias úteis.'
          ),
          (
            '4. Direitos do consumidor',
            'Esta política não limita os direitos conferidos pela lei de defesa do consumidor (Lei n.º 15/03, de 22 de julho).'
          ),
        ],
    };
  }
}
