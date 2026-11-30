import { h, icon } from '../lib/dom.js';
import { Section } from '../lib/section.js';
import { store } from '../lib/store.js';

// Shared building blocks for the legal pages (Terms, Privacy, Refunds).
// Same layout as Pricing: title with supporting text, then the content in full-width cards. The first paragraph is
// the supporting text when more content follows; tables keep their own surface.
export function S(id, title, ...body) {
  const items = body.flat().filter(Boolean); const intro = items.length > 1 && items[0].tagName === 'P' ? [...items.shift().childNodes] : null;
  const blocks = [];
  for (const el of items) {
    if (el.classList.contains('tbl-wrap')) { blocks.push(el); continue; }
    if (!blocks.at(-1)?.classList.contains('prose')) blocks.push(h('div', { class: 'card prose' }));
    blocks.at(-1).append(el);
  }
  return Section(id, { title, intro }, blocks);
}
export const P = (...t) => h('p', {}, t);
export const UL = (...items) => h('ul', {}, items.map((t) => h('li', {}, t)));
export const Toc = (items) => h('nav', { class: 'card toc', 'aria-label': 'Índice' }, h('ol', {}, items.map(([id, t]) => h('li', {}, h('a', { href: location.hash, onclick: (e) => { e.preventDefault(); document.getElementById(id)?.scrollIntoView({ behavior: 'smooth' }); } }, t)))));
export const LegalHead = (title, updated, intro) => h('div', { class: 'page-head' }, h('h1', {}, title), h('p', {}, `Última atualização: ${updated}. `, intro));
export const UPDATED = '27 de novembro de 2026';

// "Who we are": only real details from .env (COMPANY_*); nothing is shown when they are missing.
export function Company(id = 'quem') {
  const c = store.company || {};
  const lines = [c.name && `Empresa: ${c.name}`, c.nif && `NIF: ${c.nif}`, c.address && `Morada: ${c.address}`, c.phone && `Telefone: ${c.phone}`,
    c.email && h('span', {}, 'Contacto: ', h('a', { href: `mailto:${c.email}` }, c.email))].filter(Boolean);
  return lines.length ? S(id, 'Quem somos', UL(...lines)) : null;
}
export const contactLine = () => (store.company?.email ? h('a', { href: `mailto:${store.company.email}` }, store.company.email) : h('a', { href: '#/contacto' }, 'a página de contacto'));
export const backToPrices = () => h('p', { style: 'margin-top:32px' }, h('a', { class: 'btn soft sm', href: '#/precos' }, icon('zap'), 'Ver preços e planos'));
