import { h } from '../lib/dom.js';
import { S, P, UL, Toc, LegalHead, Company, backToPrices } from './legal-common.js';

// Terms and conditions. DRAFT written from how the app actually works: have it reviewed by a lawyer
// before publishing. The company's details come from .env (COMPANY_*) and only appear once filled in.
const UPDATED = '30 de novembro de 2026';

export function TermsPage() {
  const toc = [['t-servico', 'O serviço'], ['t-conta', 'Conta'], ['t-limites', 'Plano gratuito: limites'], ['t-pro', 'Funções Pro'], ['t-legendas', 'Transcrição e legendas'],
    ['t-pagamentos', 'Pagamentos'], ['t-cancelamento', 'Cancelamento e reembolso'], ['t-conteudo', 'Conteúdo e direitos de autor'], ['t-dados', 'Dados pessoais'], ['t-alteracoes', 'Alterações']];
  return h('div', { class: 'wrap terms' },
    LegalHead('Termos e condições', UPDATED, 'Ao usar o FLW Downloader ou comprar um plano, aceitas estes termos.'),
    Toc(toc),

    S('t-servico', '1. O serviço',
      P('O FLW Downloader permite descarregar vídeo e áudio de sites públicos, reproduzir ficheiros, gerar e ler códigos QR e, no plano Pro, transcrever, traduzir e legendar vídeos. Há um plano gratuito e planos Pro pagos, descritos na página ', h('a', { href: '#/precos' }, 'Preços'), '.')),

    S('t-conta', '2. Conta',
      P('Podes usar as funções gratuitas sem conta. Para comprar um plano Pro ou usar funções Pro precisas de uma conta, com um email válido: ativa-la com um código que te enviamos. Uma conta que não seja ativada é apagada ao fim de 7 dias. És responsável pela tua palavra-passe e pelo que é feito com a tua conta.')),

    S('t-limites', '3. Plano gratuito: limites de download',
      UL(
        h('span', {}, h('b', {}, '5 downloads por dia. '), 'Cada vídeo, áudio ou vídeo de uma playlist conta como um download.'),
        h('span', {}, h('b', {}, 'Só 1 desses 5 pode ser em qualidade máxima'), ', ou seja, acima de 720p, ou a opção “Melhor qualidade”. Os restantes são descarregados até 720p. Só áudio (MP3) nunca conta como qualidade máxima.'),
        'As playlists no plano gratuito são sempre descarregadas até 720p.',
        'O dia conta da meia-noite à meia-noite, hora de Luanda. Os contadores voltam a zero todos os dias e o que não usares não passa para o dia seguinte.',
        'Com conta, os downloads contam para a conta. Sem conta, contam para a ligação à internet de onde chegam (os contadores usam uma impressão cifrada do endereço IP).',
        'Se um download falhar ou for cancelado, não conta.',
        'Os ficheiros do plano gratuito ficam disponíveis 60 minutos e depois são apagados automaticamente.',
        'Sem conta, o ficheiro é apagado do servidor assim que o guardas no teu aparelho.'),
      P('Estes limites também se aplicam à API para contas gratuitas. Nos planos Pro não há limite diário de downloads e a qualidade máxima está sempre disponível.')),

    S('t-pro', '4. Funções Pro',
      P('Os planos Pro (Base, Plus e Max) incluem, além do que está no plano gratuito:'),
      UL('downloads sem limite diário e sempre na qualidade máxima disponível;', 'no Leitor de vídeo: descarregar o mesmo vídeo noutra qualidade, transcrever, traduzir e legendar;',
        'transcrição automática (Whisper), tradução para inglês e edição da transcrição;', 'gravação de legendas no vídeo (simples ou estilizadas);',
        'mais armazenamento, ficheiros disponíveis 30 a 60 dias, fila prioritária e quotas maiores na API, conforme o plano.')),

    S('t-legendas', '5. Transcrição, tradução e legendas',
      P('A transcrição e a tradução são feitas por um modelo de IA e podem ter erros: nomes, termos técnicos, sotaques e ruído de fundo são as causas mais comuns.'),
      UL('O resultado aparece primeiro só para revisão. Nada é gravado no vídeo sem a tua autorização.', 'Podes corrigir o texto antes de o usar. Se editares, as legendas palavra a palavra (karaoke) deixam de estar disponíveis para essa transcrição, porque deixam de corresponder ao texto.',
        'Para gravar legendas no vídeo tens de aprovar explicitamente a versão final. Se voltares a transcrever ou editares depois de aprovar, tens de aprovar de novo.', 'És responsável pelo texto que aprovas e publicas.')),

    S('t-pagamentos', '6. Pagamentos',
      UL('Os preços estão em Kwanzas (Kz) e cada plano dura 30 dias a partir da ativação. Se renovares o mesmo plano antes do fim, os dias somam-se; se mudares de plano, o novo começa logo.', 'Quando o plano termina, a conta passa para o gratuito e o armazenamento extra deixa de contar. O histórico mantém-se e os ficheiros ficam até ao prazo que já tinham.', 'No checkout vês o resumo e decides se continuas. Só depois de confirmares e aceitares estes termos recebes um código do pedido e os dados de pagamento: Multicaixa Express ou ATM (pagamento por referência, com Entidade e Referência) ou transferência bancária (IBAN).',
        'O plano é ativado depois de confirmarmos o comprovativo de pagamento, que envias no checkout. Numa transferência, indica o código do pedido no descritivo.', 'Os planos não renovam sozinhos e não guardamos dados de cartão ou de conta bancária.')),

    S('t-cancelamento', '7. Cancelamento e reembolso',
      P('Os detalhes estão na página ', h('a', { href: '#/reembolsos' }, 'Cancelamento e reembolso'), '.'),
      UL('Podes cancelar um pedido de pagamento a qualquer momento enquanto estiver “por aprovar”, em O meu perfil › Subscrição.', 'Se o pagamento for rejeitado (por exemplo, comprovativo ilegível ou valor errado), dizemos-te porquê e podes fazer um novo pedido.',
        'Depois de ativado, o plano mantém-se até ao fim dos 30 dias. Se pagaste e o plano não foi ativado, ou houve um erro na cobrança, contacta-nos para analisarmos o reembolso.')),

    S('t-conteudo', '8. Conteúdo e direitos de autor',
      P('Só podes descarregar conteúdo que tens o direito de guardar: o teu, conteúdo com licença que o permita, ou para uso pessoal onde a lei o permite. Não uses o serviço para contornar proteções técnicas nem para redistribuir obras de terceiros sem autorização. Os nomes e logótipos das plataformas pertencem aos seus donos.')),

    S('t-dados', '9. Dados pessoais',
      P('Os detalhes estão na ', h('a', { href: '#/privacidade' }, 'Política de privacidade'), '.'),
      P('Recolhemos só o necessário para o serviço funcionar: nome, email, palavra-passe cifrada (scrypt), definições, histórico de trabalhos e pedidos de pagamento. Na base de dados guardamos só uma impressão cifrada do IP, para contar visitantes e aplicar os limites do plano gratuito; o IP só existe nos registos técnicos do servidor web, no máximo 48 horas. Não usamos ferramentas de rastreio nem publicidade.'),
      P('Podes pedir para apagar a conta em O meu perfil › Segurança: fica desativada de imediato e recebes um email quando for apagada por completo. Tratamos os dados de acordo com a legislação angolana aplicável, incluindo a Lei n.º 22/11, de Proteção de Dados Pessoais.')),

    S('t-alteracoes', '10. Alterações a estes termos',
      P('Podemos atualizar estes termos e os limites dos planos. Mudanças que te afetem são anunciadas na app antes de entrarem em vigor; um plano já pago mantém as condições até ao fim do período.')),

    Company('t-quem'),

    backToPrices());
}
