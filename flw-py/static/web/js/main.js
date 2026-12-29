import { h } from './lib/dom.js';
import { store, on, emit, prefs } from './lib/store.js';
import { api } from './lib/api.js';
import { restore } from './lib/session.js';
import { loadLimits } from './lib/limits.js';
import { refreshJobs } from './lib/jobs-sync.js';
import { toast } from './lib/toast.js';
import { applyThemePref } from './lib/theme.js';
import { Skeleton } from './lib/skeleton.js';
import { AppHeader } from './components/app-header.js';

// Cada página é um módulo, descarregado só quando é aberta.
const PAGES = {
  home: () => import('./pages/home.js').then((m) => m.HomePage),
  historico: () => import('./pages/history.js').then((m) => m.HistoryPage),
  api: () => import('./pages/api.js').then((m) => m.ApiPage),
  conta: () => import('./pages/conta.js').then((m) => m.ContaPage),
  ferramentas: () => import('./pages/tools.js').then((m) => m.ToolsPage),
  precos: () => import('./pages/pricing.js').then((m) => m.PricingPage),
  contacto: () => import('./pages/contact.js').then((m) => m.ContactPage),
};
const TITLES = { home: 'Transferir', historico: 'Histórico', api: 'API', conta: 'O meu perfil', ferramentas: 'Ferramentas', precos: 'Preços', contacto: 'Contacto' };
// Páginas que mudam com a sessão: redesenham-se quando se entra ou sai.
const PER_USER = ['historico', 'conta', 'precos', 'ferramentas'];
let offs = [];
const ctx = { route: parse(), on: (topic, fn) => offs.push(on(topic, fn)), cleanup: (fn) => offs.push(fn) };

function parse() {
  const [path, qs = ''] = (location.hash.replace(/^#/, '') || '/').split('?');
  const [, page = '', sub = ''] = path.split('/');
  return { page: PAGES[page || 'home'] ? page || 'home' : 'home', sub, query: new URLSearchParams(qs) };
}

const main = h('main', { id: 'main', tabindex: '-1', style: 'outline:none' });
let renderId = 0;
async function render() {
  offs.forEach((off) => off()); offs = [];
  ctx.route = parse(); const my = ++renderId;
  const brand = store.site.brand || 'FLW Downloader';
  document.title = ctx.route.page === 'home' ? store.site.title || brand : `${TITLES[ctx.route.page]} · ${brand}`;
  const slow = setTimeout(() => { if (my === renderId) main.replaceChildren(h('div', { class: 'wrap', style: 'padding:40px 0' }, Skeleton({ lines: 3, box: true }))); }, 120);
  try {
    const Page = await PAGES[ctx.route.page]();
    if (my !== renderId) return;
    main.replaceChildren(Page(ctx));
  } catch (e) {
    if (my === renderId) main.replaceChildren(h('div', { class: 'wrap', style: 'padding:40px 0' }, h('p', { class: 'msg bad' }, 'Não consegui abrir esta página. Verifica a ligação e recarrega.'), h('pre', { class: 'small mut' }, String(e.message || e))));
  } finally { clearTimeout(slow); }
  emit('route');
}

let last = '';
window.addEventListener('hashchange', () => { const k = parse().page; render(); if (k !== last) { window.scrollTo(0, 0); main.focus({ preventScroll: true }); } last = k; });
// Ao voltar ao separador, traz o que entretanto se fez na app.
document.addEventListener('visibilitychange', () => { if (!document.hidden) refreshJobs().catch(() => {}); });
const track = () => { if (store.user) api('/api/app/events', { body: { events: [{ event: 'screen', value: ctx.route.page }] } }).catch(() => {}); };

(async () => {
  const boot = JSON.parse(document.getElementById('boot').textContent);
  store.site = boot.site; store.plans = boot.plans;
  if (prefs().theme) applyThemePref(prefs().theme);
  try { await restore(); } catch (e) { toast(e.message, 'bad'); }
  document.getElementById('boot-skel')?.remove();
  document.getElementById('app').append(AppHeader(ctx));
  document.getElementById('app-main').append(main);
  last = ctx.route.page; await render(); emit('user');
  let who = store.user?.id;
  on('user', () => { if (who === store.user?.id) return; who = store.user?.id; if (PER_USER.includes(ctx.route.page)) render(); });
  on('finished', () => { loadLimits(); });
  on('route', track); track();
})();
