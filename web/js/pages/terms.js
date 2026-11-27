import { h, icon } from '../lib/dom.js';

// Terms and conditions. DRAFT written from how the app actually works: have it reviewed by a lawyer
// before publishing. Fill LEGAL with the company's real details; the "Quem somos" section only appears
// once they are filled in (nothing is invented here).
const LEGAL = { company: '', nif: '', address: '', email: '' };
const UPDATED = '27 de novembro de 2026';

const S = (id, title, ...body) => h('section', { class: 'terms-sec', 'aria-labelledby': id }, h('h2', { id }, title), body);
const P = (...t) => h('p', {}, t);
const UL = (...items) => h('ul', {}, items.map((t) => h('li', {}, t)));

export function TermsPage() {
  const hasLegal = Object.values(LEGAL).some(Boolean);
  const toc = [['t-servico', 'O serviço'], ['t-conta', 'Conta'], ['t-limites', 'Plano gratuito: limites'], ['t-pro', 'Funções Pro'], ['t-legendas', 'Transcrição e legendas'],
    ['t-pagamentos', 'Pagamentos'], ['t-cancelamento', 'Cancelamento e reembolso'], ['t-conteudo', 'Conteúdo e direitos de autor'], ['t-dados', 'Dados pessoais'], ['t-alteracoes', 'Alterações']];
  return h('div', { class: 'wrap terms', style: 'padding-bottom:56px' },
    h('div', { class: 'page-head' }, h('h1', { style: 'font-size:clamp(1.8rem,4vw,2.6rem)' }, 'Termos e condições'), h('p', {}, `Última atualização: ${UPDATED}. Ao usar o FLW Downloader ou comprar um plano, aceitas estes termos.`)),
    h('nav', { class: 'card terms-toc', 'aria-label': 'Índice' }, h('ol', {}, toc.map(([id, t]) => h('li', {}, h('a', { href: `#/termos`, onclick: (e) => { e.preventDefault(); document.getElementById(id)?.scrollIntoView({ behavior: 'smooth' }); } }, t))))),

    S('t-servico', '1. O serviço',
      P('O FLW Downloader permite descarregar vídeo e áudio de sites públicos, reproduzir ficheiros, gerar e ler códigos QR e, no plano Pro, transcrever, traduzir e legendar vídeos. Há um plano gratuito e planos Pro pagos, descritos na página ', h('a', { href: '#/precos' }, 'Preços'), '.')),

    S('t-conta', '2. Conta',
      P('Podes usar as funções gratuitas sem conta. Para comprar um plano Pro ou usar funções Pro precisas de uma conta, com um email válido. És responsável pela tua palavra-passe e pelo que é feito com a tua conta.')),

    S('t-limites', '3. Plano gratuito: limites de download',
      UL(
        h('span', {}, h('b', {}, '5 downloads por dia. '), 'Cada vídeo, áudio ou vídeo de uma playlist conta como um download.'),
        h('span', {}, h('b', {}, 'Só 1 desses 5 pode ser em qualidade máxima'), ', ou seja, acima de 720p, ou a opção “Melhor qualidade”. Os restantes são descarregados até 720p. Só áudio (MP3) nunca conta como qualidade máxima.'),
        'As playlists no plano gratuito são sempre descarregadas até 720p.',
        'O dia conta da meia-noite à meia-noite, hora de Luanda. Os contadores voltam a zero todos os dias e o que não usares não passa para o dia seguinte.',
        'Com conta, os downloads contam para a conta. Sem conta, contam para a ligação à internet de onde chegam (usamos uma impressão cifrada do endereço IP, nunca o próprio endereço).',
        'Se um download falhar ou for cancelado, não conta.',
        'Os ficheiros do plano gratuito ficam disponíveis 60 minutos e depois são apagados automaticamente.'),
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
      UL('Os preços estão em Kwanzas (Kz) e cada plano dura 30 dias a partir da ativação.', 'No checkout vês o resumo e decides se continuas. Só depois de confirmares e aceitares estes termos recebes uma referência e os dados para transferência bancária ou Multicaixa Express.',
        'O plano é ativado depois de confirmarmos o comprovativo de pagamento. Indica sempre a referência na transferência.', 'Os planos não renovam sozinhos e não guardamos dados de cartão ou de conta bancária.')),

    S('t-cancelamento', '7. Cancelamento e reembolso',
      UL('Podes cancelar um pedido de pagamento a qualquer momento enquanto estiver “por aprovar”, em O meu perfil › Subscrição.', 'Se o pagamento for rejeitado (por exemplo, comprovativo ilegível ou valor errado), dizemos-te porquê e podes fazer um novo pedido.',
        'Depois de ativado, o plano mantém-se até ao fim dos 30 dias. Se pagaste e o plano não foi ativado, ou houve um erro na cobrança, contacta-nos para analisarmos o reembolso.')),

    S('t-conteudo', '8. Conteúdo e direitos de autor',
      P('Só podes descarregar conteúdo que tens o direito de guardar: o teu, conteúdo com licença que o permita, ou para uso pessoal onde a lei o permite. Não uses o serviço para contornar proteções técnicas nem para redistribuir obras de terceiros sem autorização. Os nomes e logótipos das plataformas pertencem aos seus donos.')),

    S('t-dados', '9. Dados pessoais',
      P('Recolhemos só o necessário para o serviço funcionar: nome, email, palavra-passe cifrada (scrypt), definições, histórico de trabalhos e pedidos de pagamento. Os IP nunca são guardados: só uma impressão cifrada, para contar visitantes e aplicar os limites do plano gratuito. Não usamos ferramentas de rastreio nem publicidade.'),
      P('Podes apagar a tua conta a qualquer momento em O meu perfil › Segurança; os dados da conta são eliminados. Tratamos os dados de acordo com a legislação angolana aplicável, incluindo a Lei n.º 22/11, de Proteção de Dados Pessoais.')),

    S('t-alteracoes', '10. Alterações a estes termos',
      P('Podemos atualizar estes termos e os limites dos planos. Mudanças que te afetem são anunciadas na app antes de entrarem em vigor; um plano já pago mantém as condições até ao fim do período.')),

    hasLegal ? S('t-quem', 'Quem somos', UL(...[LEGAL.company && `Empresa: ${LEGAL.company}`, LEGAL.nif && `NIF: ${LEGAL.nif}`, LEGAL.address && `Morada: ${LEGAL.address}`, LEGAL.email && h('span', {}, 'Contacto: ', h('a', { href: `mailto:${LEGAL.email}` }, LEGAL.email))].filter(Boolean))) : null,

    h('p', { style: 'margin-top:32px' }, h('a', { class: 'btn soft sm', href: '#/precos' }, icon('zap'), 'Ver preços e planos')));
}
