import { h, icon } from '../lib/dom.js';
import { jobList } from '../lib/store.js';
import { STATUS } from '../lib/format.js';
import { debounce } from '../lib/skeleton.js';
import { PlatformFilter } from '../components/platform-filter.js';
import { DownloadList } from '../components/download-list.js';
import { openJob, askDelete } from '../components/job-dialog.js';

// Job history only: no subtitle or conversion controls here (those live under Ferramentas).
export function HistoryPage(ctx) {
  const f = { p: ctx.route.query.get('p') || 'all', q: '', s: 'all' };
  const chips = h('div'); const list = DownloadList({
    empty: [h('strong', {}, 'Nada por aqui'), h('span', {}, 'Nenhum trabalho corresponde a este filtro.'), h('a', { href: '#/' }, 'Descarregar um vídeo')],
    onOpen: openJob, onDelete: askDelete,
  });
  ctx.cleanup(() => list.destroy());
  const search = h('input', { class: 'input', type: 'search', placeholder: 'Pesquisar no histórico', 'aria-label': 'Pesquisar no histórico', oninput: debounce((e) => { f.q = e.target.value.toLowerCase(); list.reset(); draw(); }, 250) });
  const status = h('select', { class: 'input', 'aria-label': 'Estado', style: 'width:auto', onchange: (e) => { f.s = e.target.value; list.reset(); draw(); } },
    [['all', 'Todos os estados'], ...['running', 'queued', 'done', 'error', 'expired'].map((k) => [k, STATUS[k]])].map(([v, l]) => h('option', { value: v }, l)));
  function draw() {
    const all = jobList();
    chips.replaceChildren(PlatformFilter({ value: f.p, list: all, onChange: (id) => { f.p = id; history.replaceState(null, '', id === 'all' ? '#/historico' : `#/historico?p=${id}`); list.reset(); draw(); } }));
    list.set(all.filter((j) => (f.p === 'all' || (j.platform || 'other') === f.p) && (f.s === 'all' || j.status === f.s) && (!f.q || (j.title || '').toLowerCase().includes(f.q))));
  }
  ctx.on('jobs', draw); draw();
  return h('div', { class: 'wrap' },
    h('div', { class: 'page-head' }, h('h1', {}, 'Histórico'), h('p', {}, 'Tudo o que descarregaste na app e aqui. Os ficheiros ficam disponíveis durante o prazo do teu plano; o registo fica no histórico.')),
    h('div', { class: 'filters' }, chips, h('div', { class: 'row' }, h('div', { class: 'search' }, icon('search'), search), status)), list.el);
}
