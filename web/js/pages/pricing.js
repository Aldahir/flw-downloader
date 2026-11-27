import { h, icon, fill } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { store } from '../lib/store.js';
import { openCheckout } from '../components/checkout-dialog.js';
import { openAuth } from '../components/auth-dialog.js';

const kz = (n) => `${Number(n).toLocaleString('pt-PT')} Kz`;

// What changes between the free plan and any Pro plan (the Pro tiers differ in storage, days and API quotas).
const COMPARE = [
  ['Downloads por dia', '5', 'Sem limite'],
  ['Qualidade máxima (acima de 720p)', '1 por dia', 'Sempre'],
  ['Playlists', 'Até 720p', 'Qualquer qualidade'],
  ['Leitor de vídeo com codecs', true, true],
  ['Códigos QR e leitor de QR', true, true],
  ['Leitor: descarregar noutra qualidade', false, true],
  ['Transcrição automática (Whisper)', false, true],
  ['Tradução para inglês', false, true],
  ['Editar a transcrição antes de usar', false, true],
  ['Gravar legendas no vídeo (depois de aprovares)', false, true],
  ['Fila prioritária', false, true],
];
const FAQ = [
  ['Preciso de conta para comprar?', 'Sim. O plano fica associado à tua conta; sem conta não há onde o ativar. Podes ver os preços sem entrar.'],
  ['Como pago?', 'Por transferência bancária ou Multicaixa Express, em Kz. No checkout recebes uma referência e os dados de pagamento; depois envias o comprovativo.'],
  ['Quando fica ativo?', 'Assim que confirmarmos o comprovativo. Vês o estado do pedido em O meu perfil › Subscrição.'],
  ['Renova sozinho?', 'Não. Não guardamos dados de pagamento: para continuar no Pro depois dos 30 dias, fazes um novo pedido.'],
  ['Posso desistir?', 'Sim. Enquanto o pedido estiver por aprovar, cancelas com um clique. Vê os Termos para pagamentos já aprovados.'],
];

export function PricingPage(ctx) {
  const root = h('div', { class: 'wrap', style: 'padding-bottom:56px' });
  const head = h('div', { class: 'page-head' },
    h('h1', { style: 'font-size:clamp(1.8rem,4vw,2.6rem)' }, 'Preços e benefícios'),
    h('p', {}, 'Começa grátis. Passa para o Pro quando precisares de downloads sem limite, qualidade máxima e legendas com IA. Pagamento em Kz por transferência ou Multicaixa Express.'));
  fill(root, head, h('p', { class: 'mut' }, 'A carregar os planos…'));

  async function draw() {
    let cat, sub = null;
    try { [cat, sub] = await Promise.all([api('/api/billing/plans'), store.user ? api('/api/me/subscription').catch(() => null) : null]); }
    catch (e) { fill(root, head, h('p', { class: 'msg bad' }, e.message)); return; }
    const current = sub?.plan || (store.user ? 'free' : null);

    const choose = (p) => () => {
      if (!store.user) { openAuth('register', () => openCheckout({ kind: 'plan', itemId: p.id, label: p.label, amountKz: p.price, benefits: p.benefits }, () => { location.hash = '#/conta/subscricao'; })); return; }
      openCheckout({ kind: 'plan', itemId: p.id, label: p.label, amountKz: p.price, benefits: p.benefits }, () => { location.hash = '#/conta/subscricao'; });
    };
    const card = (p, { free = false, featured = false } = {}) => {
      const mine = current === p.id;
      const action = free
        ? (store.user ? h('span', { class: 'pill' }, mine ? 'O teu plano' : 'Incluído') : h('button', { class: 'btn line sm', onclick: () => openAuth('register') }, 'Criar conta grátis'))
        : mine ? h('span', { class: 'pill ok' }, 'O teu plano')
          : h('button', { class: `btn sm${featured ? '' : ' line'}`, onclick: choose(p) }, icon('zap'), store.user ? `Escolher ${p.label}` : 'Entrar e escolher');
      return h('article', { class: `card price-card${featured ? ' featured' : ''}${mine ? ' ok' : ''}`, 'aria-label': `Plano ${p.label}` },
        featured ? h('span', { class: 'pill run price-tag' }, 'Mais escolhido') : null,
        h('h2', { class: 'price-name' }, p.label),
        h('p', { class: 'price-amount' }, free ? h('b', {}, 'Grátis') : [h('b', {}, kz(p.price)), h('span', { class: 'mut small' }, ' / 30 dias')]),
        h('ul', { class: 'files price-list' }, p.benefits.map((t) => h('li', {}, h('span', {}, icon('check'), ' ', t)))),
        action);
    };
    const mark = (v) => (v === true ? h('span', { class: 'ok', 'aria-label': 'Incluído' }, icon('check')) : v === false ? h('span', { class: 'mut', 'aria-label': 'Não incluído' }, '—') : v);

    fill(root, head,
      !store.user ? h('p', { class: 'msg warn' }, 'Para comprar um plano precisas de uma conta. ', h('button', { class: 'linkish', onclick: () => openAuth('login') }, 'Entrar'), ' ou ', h('button', { class: 'linkish', onclick: () => openAuth('register') }, 'criar conta grátis'), '.') : null,
      h('div', { class: 'price-grid' }, card(cat.free, { free: true }), cat.plans.map((p) => card(p, { featured: p.id === 'pro_plus' }))),
      h('h2', { style: 'margin-top:40px' }, 'Gratuito ou Pro?'),
      h('p', { class: 'mut small', id: 'cmp-note' }, 'Os três planos Pro têm as mesmas funções; mudam o armazenamento, os dias de validade e as quotas da API.'),
      h('div', { class: 'tbl-wrap' }, h('table', { class: 'tbl plan-cmp', 'aria-describedby': 'cmp-note' },
        h('thead', {}, h('tr', {}, h('th', { scope: 'col' }, 'Função'), h('th', { scope: 'col' }, 'Gratuito'), h('th', { scope: 'col' }, 'Pro'))),
        h('tbody', {}, COMPARE.map(([f, a, b]) => h('tr', {}, h('th', { scope: 'row' }, f), h('td', {}, mark(a)), h('td', {}, mark(b))))))),
      h('h2', { style: 'margin-top:40px' }, 'Perguntas frequentes'),
      h('div', { class: 'faq' }, FAQ.map(([q, a]) => h('details', { class: 'card' }, h('summary', {}, q), h('p', { class: 'mut' }, a)))),
      h('p', { class: 'mut small', style: 'margin-top:24px' }, 'Ao comprar aceitas os ', h('a', { href: '#/termos' }, 'Termos e condições'), '. Preços em Kwanzas (Kz).'));
  }
  ctx.on('user', draw); draw();
  return root;
}
