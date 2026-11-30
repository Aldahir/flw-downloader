import { h, icon } from '../lib/dom.js';
import { store } from '../lib/store.js';

// Shared building blocks for the legal pages (Terms, Privacy, Refunds).
export const S = (id, title, ...body) => h('section', { class: 'terms-sec', 'aria-labelledby': id }, h('h2', { id }, title), body);
export const P = (...t) => h('p', {}, t);
export const UL = (...items) => h('ul', {}, items.map((t) => h('li', {}, t)));
export const Toc = (items) => h('nav', { class: 'card terms-toc', 'aria-label': 'Índice' }, h('ol', {}, items.map(([id, t]) => h('li', {}, h('a', { href: location.hash, onclick: (e) => { e.preventDefault(); document.getElementById(id)?.scrollIntoView({ behavior: 'smooth' }); } }, t)))));
export const LegalHead = (title, updated, intro) => h('div', { class: 'page-head' }, h('h1', { style: 'font-size:clamp(1.8rem,4vw,2.6rem)' }, title), h('p', {}, `Última atualização: ${updated}. `, intro));
export const UPDATED = '27 de novembro de 2026';

// "Who we are": only real details from .env (COMPANY_*); nothing is shown when they are missing.
export function Company(id = 'quem') {
  const c = store.company || {};
  const lines = [c.name && `Empresa: ${c.name}`, c.nif && `NIF: ${c.nif}`, c.address && `Morada: ${c.address}`, c.phone && `Telefone: ${c.phone}`,
    c.email && h('span', {}, 'Contacto: ', h('a', { href: `mailto:${c.email}` }, c.email))].filter(Boolean);
  return lines.length ? S(id, 'Quem somos', UL(...lines)) : null;
}
export const contactLine = () => (store.company?.email ? h('a', { href: `mailto:${store.company.email}` }, store.company.email) : 'o contacto indicado no rodapé');
export const backToPrices = () => h('p', { style: 'margin-top:32px' }, h('a', { class: 'btn soft sm', href: '#/precos' }, icon('zap'), 'Ver preços e planos'));
