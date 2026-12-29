import { h } from './dom.js';

// A page section: header (eyebrow, title, supporting text) and content. Used by Pricing and the legal pages.
export const Section = (id, { eyebrow, title, intro }, ...body) => h('section', { class: 'page-sec', id, 'aria-labelledby': `${id}-t` },
  h('header', { class: 'sec-head' }, eyebrow ? h('span', { class: 'eyebrow' }, eyebrow) : null, h('h2', { id: `${id}-t` }, title), intro ? h('p', { class: 'mut' }, intro) : null), body);
