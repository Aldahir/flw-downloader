import { h, icon } from '../lib/dom.js';
import { store } from '../lib/store.js';
import { Section } from '../lib/section.js';
import { openCheckout, kz } from '../components/checkout-dialog.js';
import { openAuth } from '../components/auth-dialog.js';

const FAQ = [
  ['Preciso de conta para comprar?', 'Sim. O plano fica associado à tua conta e vale na app e no navegador.'],
  ['Como pago?', 'Em Kz, por Multicaixa ou transferência bancária. Os dados aparecem depois de confirmares o plano.'],
  ['Quando fica ativo?', 'Assim que confirmarmos o comprovativo que envias. Vês o estado em O meu perfil › Subscrição.'],
  ['Renova sozinho?', 'Não. Para continuar no Pro depois do prazo, fazes um novo pedido.'],
];

export function PricingPage() {
  const current = store.limits?.current.plan || (store.user ? 'free' : null);
  const choose = (p) => () => (store.user ? openCheckout(p, () => { location.hash = '#/conta/subscricao'; }) : openAuth('register', () => openCheckout(p, () => { location.hash = '#/conta/subscricao'; })));
  const card = (p) => {
    const mine = current === p.id;
    const action = mine ? h('span', { class: 'pill ok' }, 'O teu plano')
      : !p.price ? (store.user ? h('span', { class: 'pill' }, 'Incluído') : h('button', { class: 'btn line', onclick: () => openAuth('register') }, 'Criar conta grátis'))
        : h('button', { class: `btn${p.popular ? '' : ' line'}`, onclick: choose(p) }, icon('zap'), `Escolher ${p.label}`);
    return h('article', { class: `card price-card${p.popular ? ' featured' : ''}${mine ? ' ok' : ''}`, 'aria-label': `Plano ${p.label}` },
      p.popular ? h('span', { class: 'pill price-tag' }, 'Mais escolhido') : null,
      h('div', { class: 'price-top' }, h('h2', { class: 'price-name' }, p.label),
        h('p', { class: 'price-amount' }, p.price ? [h('b', {}, kz(p.price)), h('span', { class: 'mut small' }, ' / 30 dias')] : h('b', {}, 'Grátis'))),
      h('ul', { class: 'price-list' }, p.benefits.map((t) => h('li', {}, icon('check'), h('span', {}, t)))),
      h('div', { class: 'price-action' }, action));
  };
  return h('div', { class: 'wrap' },
    h('div', { class: 'page-head' }, h('h1', {}, 'Preços e benefícios'), h('p', {}, 'Começa grátis. Passa para o Pro quando precisares de downloads sem limite e qualidade máxima. Pagamento em Kz.')),
    h('div', { class: 'price-grid' }, store.plans.map(card)),
    Section('pr-faq', { eyebrow: 'Dúvidas', title: 'Perguntas frequentes' }, h('div', { class: 'faq' }, FAQ.map(([q, a]) => h('details', { class: 'card' }, h('summary', {}, q), h('p', { class: 'mut' }, a))))),
    h('p', { class: 'mut small pr-foot' }, 'Ao comprar aceitas os ', h('a', { href: '/p/termos' }, 'Termos de utilização'), '. Preços em Kwanzas (Kz).'));
}
