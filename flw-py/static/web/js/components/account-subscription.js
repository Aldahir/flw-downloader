import { h, fill, icon } from '../lib/dom.js';
import { Skeleton } from '../lib/skeleton.js';
import { api } from '../lib/api.js';
import { openCheckout, PaymentSteps, kz } from './checkout-dialog.js';

const STATUS = { pending: ['Por aprovar', ''], approved: ['Aprovado', 'ok'], rejected: ['Rejeitado', 'bad'] };
const fmtMB = (mb) => (mb >= 1024 ? `${(mb / 1024).toFixed(mb % 1024 ? 1 : 0)} GB` : `${mb} MB`);

export function SubscriptionTab() {
  const root = h('div', { class: 'panel' }); fill(root, h('h2', {}, 'Subscrição'), Skeleton({ lines: 2, box: true, cards: 3 }));
  async function draw() {
    let d;
    try { d = await api('/api/billing'); } catch (e) { return fill(root, h('h2', {}, 'Subscrição'), h('p', { class: 'msg bad' }, e.message)); }
    const u = d.usage, pct = Math.min(100, (u.storage_used_mb / u.storage_mb) * 100);
    const pending = d.requests.find((r) => r.status === 'pending');
    fill(root, h('h2', {}, 'Subscrição'),
      h('div', { class: 'card' }, h('span', { class: 'pill ok' }, `Plano ${d.current.label}`),
        d.current.until ? h('p', { class: 'mut small' }, `Ativo até ${d.current.until}. Não renova sozinho.`) : null,
        u.limited ? h('p', {}, `Hoje: ${u.downloads_left} de ${u.per_day} downloads disponíveis · qualidade máxima: ${u.hq_left > 0 ? 'disponível' : 'já usada'}.`) : h('p', {}, 'Downloads sem limite diário.')),
      h('div', { class: 'card' }, h('h3', {}, 'Armazenamento'), h('p', { class: 'mut small' }, `${u.storage_used_mb} MB de ${fmtMB(u.storage_mb)} usados`),
        h('div', { class: `bar ${pct >= 100 ? 'bad' : pct >= 80 ? 'warn' : ''}`, role: 'progressbar', 'aria-label': 'Armazenamento usado', 'aria-valuenow': Math.round(pct), 'aria-valuemax': 100 }, h('i', { style: `width:${pct}%` }))),
      pending ? h('div', { class: 'card' }, h('h3', {}, `Pagamento por concluir: ${pending.label}`), PaymentSteps(d, pending)) : null,
      h('h3', {}, 'Planos Pro'), h('p', { class: 'mut small' }, 'Pagamento por transferência bancária ou Multicaixa; o plano fica ativo depois de confirmarmos o comprovativo.'),
      h('div', { class: 'plan-cards' }, d.plans.filter((p) => p.price).map((p) => h('article', { class: `card${p.id === d.current.plan ? ' ok' : ''}` }, h('h3', {}, p.label), h('p', { class: 'mut' }, `${kz(p.price)} / 30 dias`),
        h('ul', { class: 'files' }, p.benefits.map((t) => h('li', {}, h('span', {}, icon('check'), ' ', t)))),
        h('button', { class: 'btn sm', disabled: !!pending, onclick: () => openCheckout(p, draw) }, p.id === d.current.plan ? 'Renovar' : 'Escolher')))),
      d.requests.length ? h('div', { class: 'card' }, h('h3', {}, 'Os meus pedidos'), h('ul', { class: 'files' }, d.requests.map((r) => {
        const [label, cls] = STATUS[r.status] || [r.status, ''];
        return h('li', {}, h('div', {}, h('b', {}, r.label), h('div', { class: 'mut small' }, `${kz(r.amount_kz)} · ref. ${r.reference}`), r.status === 'rejected' && r.note ? h('div', { class: 'mut small' }, `Motivo: ${r.note}`) : null), h('span', { class: `pill ${cls}` }, label));
      }))) : null);
  }
  draw();
  return root;
}
