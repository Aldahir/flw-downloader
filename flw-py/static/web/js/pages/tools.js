import { h, icon } from '../lib/dom.js';
import { loadCss } from '../lib/load-css.js';
import { Skeleton } from '../lib/skeleton.js';

// Each tool is its own module, downloaded only when its tab is opened.
const TABS = [
  ['leitor', 'play', 'Leitor de vídeo', () => import('./player.js').then((m) => m.PlayerPanel)],
  ['mp3', 'refresh-cw', 'Converter para MP3', () => import('./converter.js').then((m) => m.ConverterPanel)],
  ['qr', 'qr-code', 'Códigos QR', () => import('./qr.js').then((m) => m.QrPanel)],
  ['leitor-qr', 'scan-line', 'Leitor de QR', () => import('./qr-reader.js').then((m) => m.QrReaderPanel)],
];

export function ToolsPage(ctx) {
  const tabs = TABS;
  const cur = tabs.find((t) => t[0] === ctx.route.sub) || tabs[0];
  const slot = h('div', {}, Skeleton({ lines: 2, box: true }));
  let alive = true; ctx.cleanup(() => { alive = false; });
  Promise.all([cur[3](), loadCss('/static/web/css/tools.css', { after: true })]).then(([Panel]) => { if (alive) slot.replaceChildren(Panel(ctx)); })
    .catch((e) => { if (alive) slot.replaceChildren(h('p', { class: 'msg bad' }, `Não consegui abrir esta ferramenta: ${e.message}`)); });
  return h('div', { class: 'wrap' },
    h('div', { class: 'page-head' }, h('h1', {}, 'Ferramentas'), h('p', {}, 'Leitor de vídeo, conversão para MP3 e códigos QR.')),
    h('div', { class: 'tool-layout' },
      h('nav', { class: 'side', 'aria-label': 'Ferramentas' }, tabs.map(([id, ic, label]) => h('a', { href: `#/ferramentas/${id}`, 'aria-current': id === cur[0] ? 'page' : null }, icon(ic), label))),
      slot));
}
