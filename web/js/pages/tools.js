import { h, icon } from '../lib/dom.js';
import { Skeleton } from '../lib/skeleton.js';

// Each tool is its own module, downloaded only when its tab is opened.
const TABS = [
  ['leitor', 'play', 'Leitor de vídeo', () => import('./player.js').then((m) => m.PlayerPanel)],
  ['qr', 'qr-code', 'Códigos QR', () => import('./qr.js').then((m) => m.QrPanel)],
  ['leitor-qr', 'scan-line', 'Leitor de QR', () => import('./qr-reader.js').then((m) => m.QrReaderPanel)],
  ['legendas', 'captions', 'Legendas', () => import('../components/subtitle-tool.js').then((m) => m.SubtitleTool)],
  ['modelos', 'download', 'Modelos Whisper', () => import('../components/models-panel.js').then((m) => m.ModelsPanel)],
  ['componentes', 'wrench', 'Componentes', () => import('../components/health-panel.js').then((m) => m.HealthPanel)],
];

export function ToolsPage(ctx) {
  const cur = TABS.find((t) => t[0] === ctx.route.sub) || TABS[0];
  const slot = h('div', {}, Skeleton({ lines: 2, box: true }));
  let alive = true; ctx.cleanup(() => { alive = false; });
  cur[3]().then((Panel) => { if (alive) slot.replaceChildren(Panel(ctx)); })
    .catch((e) => { if (alive) slot.replaceChildren(h('p', { class: 'msg bad' }, `Não consegui abrir esta ferramenta: ${e.message}`)); });
  return h('div', { class: 'wrap', style: 'padding-bottom:56px' },
    h('div', { class: 'page-head' }, h('h1', { style: 'font-size:clamp(1.8rem,4vw,2.6rem)' }, 'Ferramentas'), h('p', {}, 'Leitor de vídeo com codecs, códigos QR, legendas e o estado dos componentes.')),
    h('div', { class: 'tool-layout' },
      h('nav', { class: 'side', 'aria-label': 'Ferramentas' }, TABS.map(([id, ic, label]) => h('a', { href: `#/ferramentas/${id}`, 'aria-current': id === cur[0] ? 'page' : null }, icon(ic), label))),
      slot));
}
