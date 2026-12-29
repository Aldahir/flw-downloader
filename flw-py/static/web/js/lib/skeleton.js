import { h } from './dom.js';

// Grey placeholder shapes shown while something loads, instead of "A carregar…".
export const Skeleton = ({ lines = 3, box = false, cards = 0 } = {}) => h('div', { class: 'skel-wrap', 'aria-busy': 'true', 'aria-label': 'A carregar' },
  h('div', { class: 'skel skel-title' }),
  Array.from({ length: lines }, (_, i) => h('div', { class: `skel skel-line${i === lines - 1 ? ' short' : ''}` })),
  box ? h('div', { class: 'skel skel-box' }) : null,
  cards ? h('div', { class: 'skel-cards' }, Array.from({ length: cards }, () => h('div', { class: 'skel skel-card' }))) : null);

// Call fn after the user stops typing for `ms` (search fields).
export function debounce(fn, ms = 250) { let t; return (...a) => { clearTimeout(t); t = setTimeout(() => fn(...a), ms); }; }
