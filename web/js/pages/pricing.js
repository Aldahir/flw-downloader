import { h, icon, fill } from '../lib/dom.js';
import { Skeleton } from '../lib/skeleton.js';
import { api } from '../lib/api.js';
import { store } from '../lib/store.js';
import { openCheckout, kz } from '../components/checkout-dialog.js';
import { openAuth } from '../components/auth-dialog.js';

// What changes between the free plan and any Pro plan, grouped (the Pro tiers only differ in storage,
// days and API quotas, which the plan cards above already show).
const COMPARE = [
  ['Downloads', [
    ['Downloads por dia', '5', 'Sem limite'],
    ['Qualidade acima de 720p', '1 por dia', 'Sempre'],
    ['Playlists', 'Até 720p', 'Qualquer qualidade'],
    ['Fila prioritária', false, true],
  ]],
  ['Leitor e legendas', [
    ['Leitor de vídeo com codecs, velocidade e captura de ecrã', true, true],
    ['Mudar de qualidade sem sair do leitor', false, true],
    ['Transcrição automática (Whisper)', false, true],
    ['Tradução para inglês', false, true],
    ['Editar as legendas, vendo o resultado no vídeo', false, true],
    ['Gravar legendas no vídeo (depois de aprovares)', false, true],
  ]],
  ['Outras ferramentas', [
    ['Códigos QR e leitor de QR', true, true],
    ['API para programadores', '5 pedidos/dia', '50 a 500/dia'],
  ]],
];
const FAQ = [
  ['Preciso de conta para comprar?', 'Sim. O plano fica associado à tua conta; sem conta não há onde o ativar. Podes ver os preços sem entrar.'],
  ['Como pago?', 'Em Kz, pelo Multicaixa Express ou num ATM (pagamento por referência, com Entidade e Referência), ou por transferência bancária para o nosso IBAN. Os dados aparecem no checkout, depois de confirmares.'],
  ['Quando fica ativo?', 'Assim que confirmarmos o comprovativo que envias no checkout. Vês o estado do pedido em O meu perfil › Subscrição.'],
  ['Renova sozinho?', 'Não. Não guardamos dados de cartão nem de conta: para continuar no Pro depois dos 30 dias, fazes um novo pedido.'],
  ['Posso desistir?', 'Sim. Enquanto o pedido estiver por aprovar, cancelas com um clique. Vê os Termos para pagamentos já aprovados.'],
];
const STEPS = [
  ['zap', 'Escolhe o plano', 'Vês o resumo e decides. Nada é cobrado sem confirmares.'],
  ['phone', 'Paga em Kz', 'Multicaixa Express ou ATM (referência), ou transferência por IBAN.'],
  ['upload', 'Envia o comprovativo', 'Um print ou PDF, no próprio checkout.'],
  ['badge-check', 'Pro ativo', 'Confirmamos o pagamento e o plano fica ativo por 30 dias.'],
];

const section = (id, eyebrow, title, intro, ...body) => h('section', { class: 'pr-section', 'aria-labelledby': id },
  h('header', { class: 'pr-head' }, eyebrow ? h('span', { class: 'pr-eyebrow' }, eyebrow) : null, h('h2', { id }, title), intro ? h('p', { class: 'mut' }, intro) : null), body);

export function PricingPage(ctx) {
  const root = h('div', { class: 'wrap pricing', style: 'padding-bottom:72px' });
  const head = h('div', { class: 'page-head pr-hero' },
    h('h1', { style: 'font-size:clamp(1.9rem,4.4vw,2.8rem)' }, 'Preços e benefícios'),
    h('p', {}, 'Começa grátis. Passa para o Pro quando precisares de downloads sem limite, qualidade máxima e legendas com IA. Pagamento em Kz, por Multicaixa Express ou transferência.'));
  fill(root, head, h('div', { style: 'margin-top:32px' }, Skeleton({ lines: 1, cards: 4 })));

  async function draw() {
    let cat, sub = null;
    try { [cat, sub] = await Promise.all([api('/api/billing/plans'), store.user ? api('/api/me/subscription').catch(() => null) : null]); }
    catch (e) { fill(root, head, h('p', { class: 'msg bad' }, e.message)); return; }
    const current = sub?.plan || (store.user ? 'free' : null);
    const cheapest = Math.min(...cat.plans.map((p) => p.price));

    const checkout = (p) => openCheckout({ kind: 'plan', itemId: p.id, label: p.label, amountKz: p.price, benefits: p.benefits }, () => { location.hash = '#/conta/subscricao'; });
    const choose = (p) => () => (store.user ? checkout(p) : openAuth('register', () => checkout(p)));
    const card = (p, { free = false, featured = false } = {}) => {
      const mine = current === p.id;
      const action = free
        ? (store.user ? h('span', { class: 'pill' }, mine ? 'O teu plano' : 'Incluído') : h('button', { class: 'btn line', onclick: () => openAuth('register') }, 'Criar conta grátis'))
        : mine ? h('span', { class: 'pill ok' }, 'O teu plano')
          : h('button', { class: `btn${featured ? '' : ' line'}`, onclick: choose(p) }, icon('zap'), store.user ? `Escolher ${p.label}` : 'Entrar e escolher');
      return h('article', { class: `card price-card${featured ? ' featured' : ''}${mine ? ' ok' : ''}`, 'aria-label': `Plano ${p.label}` },
        featured ? h('span', { class: 'pill price-tag' }, 'Mais escolhido') : null,
        h('div', { class: 'price-top' },
          h('h3', { class: 'price-name' }, p.label),
          h('p', { class: 'price-amount' }, free ? h('b', {}, 'Grátis') : [h('b', {}, kz(p.price)), h('span', { class: 'mut small' }, ' / 30 dias')])),
        h('ul', { class: 'price-list' }, p.benefits.map((t) => h('li', {}, icon('check'), h('span', {}, t)))),
        h('div', { class: 'price-action' }, action));
    };
    const mark = (v) => (v === true ? h('span', { class: 'cmp-yes' }, icon('check'), h('span', { class: 'sr-only' }, 'Incluído'))
      : v === false ? h('span', { class: 'cmp-no' }, h('span', { 'aria-hidden': 'true' }, '—'), h('span', { class: 'sr-only' }, 'Não incluído')) : h('span', { class: 'cmp-txt' }, v));

    const table = h('div', { class: 'tbl-wrap' }, h('table', { class: 'tbl plan-cmp' },
      h('caption', { class: 'sr-only' }, 'Comparação entre o plano Gratuito e os planos Pro'),
      h('thead', {}, h('tr', {},
        h('th', { scope: 'col', class: 'cmp-feature' }, h('span', { class: 'sr-only' }, 'Funcionalidade')),
        h('th', { scope: 'col', class: 'cmp-plan' }, h('b', {}, 'Gratuito'), h('small', {}, '0 Kz')),
        h('th', { scope: 'col', class: 'cmp-plan cmp-pro' }, h('b', {}, 'Pro'), h('small', {}, `desde ${kz(cheapest)}`)))),
      COMPARE.map(([group, rows]) => h('tbody', {},
        h('tr', { class: 'cmp-group' }, h('th', { scope: 'colgroup', colspan: 3 }, group)),
        rows.map(([f, a, b]) => h('tr', {}, h('th', { scope: 'row' }, f), h('td', {}, mark(a)), h('td', { class: 'cmp-pro' }, mark(b))))))));

    fill(root, head,
      !store.user ? h('p', { class: 'msg warn pr-note' }, 'Para comprar um plano precisas de uma conta. ', h('button', { class: 'linkish', onclick: () => openAuth('login') }, 'Entrar'), ' ou ', h('button', { class: 'linkish', onclick: () => openAuth('register') }, 'criar conta grátis'), '.') : null,
      h('div', { class: 'price-grid' }, card(cat.free, { free: true }), cat.plans.map((p) => card(p, { featured: p.id === 'pro_plus' }))),
      section('pr-cmp', 'Comparar', 'Gratuito ou Pro?', 'Os três planos Pro têm as mesmas funções; mudam o armazenamento, os dias de validade e as quotas da API.', table),
      section('pr-pay', 'Pagamento', 'Como pagar', 'Sem cartão e sem subscrições automáticas. Pagas em Kz e nós ativamos o plano.',
        h('ol', { class: 'pr-steps' }, STEPS.map(([ic, t, d], i) => h('li', { class: 'card' }, h('span', { class: 'num' }, i + 1), h('div', {}, h('h3', {}, icon(ic), ' ', t), h('p', { class: 'mut small' }, d)))))),
      section('pr-faq', 'Dúvidas', 'Perguntas frequentes', null,
        h('div', { class: 'faq' }, FAQ.map(([q, a]) => h('details', { class: 'card' }, h('summary', {}, q), h('p', { class: 'mut' }, a))))),
      h('p', { class: 'mut small pr-foot' }, 'Ao comprar aceitas os ', h('a', { href: '#/termos' }, 'Termos e condições'), '. Preços em Kwanzas (Kz).'));
  }
  ctx.on('user', draw); draw();
  return root;
}
