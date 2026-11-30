import { h, icon } from '../lib/dom.js';
import { jobList, store } from '../lib/store.js';
import { removeJob, loadOlderJobs } from '../lib/jobs-sync.js';
import { STATUS } from '../lib/format.js';
import { debounce } from '../lib/skeleton.js';
import { toast } from '../lib/toast.js';
import { PlatformFilter } from '../components/platform-filter.js';
import { DownloadList } from '../components/download-list.js';
import { openJob } from '../components/job-dialog.js';

// Job history only: no subtitle or conversion controls here (those live under Ferramentas).
export function HistoryPage(ctx) {
  const f = { p: ctx.route.query.get('p') || 'all', q: '', s: 'all' };
  let loadingOlder = false;
  const older = h('button', { class: 'btn soft sm', hidden: true, onclick: () => more() }, 'Carregar trabalhos mais antigos');
  async function more() {
    if (loadingOlder || !store.jobsHasMore) return;
    loadingOlder = true; older.disabled = true;
    try { await loadOlderJobs(); } catch (e) { toast(e.message, 'bad'); } finally { loadingOlder = false; older.disabled = false; }
  }
  const chips = h('div'); const list = DownloadList({
    empty: [h('strong', {}, 'Nada por aqui'), h('span', {}, 'Nenhum trabalho corresponde a este filtro.'), h('a', { href: '#/' }, 'Descarregar um vídeo')],
    onOpen: openJob, onDelete: async (id) => { if (confirm('Apagar este trabalho e todos os seus ficheiros? Não dá para desfazer.')) { try { await removeJob(id); } catch (e) { toast(e.message, 'bad'); } } },
    onEnd: () => more(),
  });
  ctx.cleanup(() => list.destroy());
  const search = h('input', { class: 'input', type: 'search', placeholder: 'Pesquisar no histórico', 'aria-label': 'Pesquisar no histórico', oninput: debounce((e) => { f.q = e.target.value.toLowerCase(); list.reset(); draw(); }, 250) });
  const status = h('select', { class: 'input', 'aria-label': 'Estado', style: 'width:auto', onchange: (e) => { f.s = e.target.value; list.reset(); draw(); } },
    [['all', 'Todos os estados'], ...['running', 'queued', 'done', 'error', 'cancelled', 'expired'].map((k) => [k, STATUS[k] || 'Expirado'])].map(([v, l]) => h('option', { value: v }, l)));
  function draw() {
    const all = jobList();
    chips.replaceChildren(PlatformFilter({ value: f.p, list: all, onChange: (id) => { f.p = id; history.replaceState(null, '', id === 'all' ? '#/historico' : `#/historico?p=${id}`); list.reset(); draw(); } }));
    list.set(all.filter((j) => (f.p === 'all' || (j.platform || 'other') === f.p) && (f.s === 'all' || j.status === f.s) && (!f.q || (j.title || '').toLowerCase().includes(f.q))));
    older.hidden = !store.jobsHasMore;
  }
  ctx.on('jobs', draw); draw();
  return h('div', { class: 'wrap', style: 'padding-bottom:48px' },
    h('div', { class: 'page-head' }, h('h1', { style: 'font-size:clamp(1.8rem,4vw,2.6rem)' }, 'Histórico'), h('p', {}, 'Tudo o que descarregaste ou abriste. Os ficheiros ficam disponíveis durante o prazo do teu plano; o registo fica no histórico.')),
    h('div', { class: 'filters' }, chips, h('div', { class: 'row' }, h('div', { class: 'search' }, icon('search'), search), status)), list.el, h('div', { class: 'row', style: 'justify-content:center;margin-top:16px' }, older));
}
