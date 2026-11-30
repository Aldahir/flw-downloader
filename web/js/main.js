import { h } from './lib/dom.js';
import { api, consumeBoot } from './lib/api.js';
import { store, on, emit } from './lib/store.js';
import { refreshJobs } from './lib/jobs-sync.js';
import { toast } from './lib/toast.js';
import { applyThemePref } from './lib/theme.js';
import { Skeleton } from './lib/skeleton.js';
import { AppHeader } from './components/app-header.js';
import { AppFooter } from './components/app-footer.js';
import { CookieNotice } from './components/cookie-notice.js';
import { loadModels } from './components/models-panel.js';
import { loadHealth } from './components/health-panel.js';
import { loadLimits } from './lib/limits.js';

// Each page is its own module, downloaded only when it is first opened (code split by page).
const PAGES = {
  home: () => import('./pages/home.js').then((m) => m.HomePage),
  historico: () => import('./pages/history.js').then((m) => m.HistoryPage),
  api: () => import('./pages/api.js').then((m) => m.ApiPage),
  conta: () => import('./pages/conta.js').then((m) => m.ContaPage),
  ferramentas: () => import('./pages/tools.js').then((m) => m.ToolsPage),
  admin: () => import('./pages/admin.js').then((m) => m.AdminPage),
  precos: () => import('./pages/pricing.js').then((m) => m.PricingPage),
  termos: () => import('./pages/terms.js').then((m) => m.TermsPage),
  privacidade: () => import('./pages/privacy.js').then((m) => m.PrivacyPage),
  reembolsos: () => import('./pages/refunds.js').then((m) => m.RefundsPage),
};
const TITLES = { home: 'Transferir', historico: 'Histórico', api: 'API', conta: 'O meu perfil', ferramentas: 'Ferramentas', admin: 'Admin', precos: 'Preços', termos: 'Termos e condições', privacidade: 'Política de privacidade', reembolsos: 'Cancelamento e reembolso' };
let offs = [];
const ctx = { route: parse(), on: (topic, fn) => offs.push(on(topic, fn)), cleanup: (fn) => offs.push(fn) };

function parse() {
  const [path, qs = ''] = (location.hash.replace(/^#/, '') || '/').split('?');
  let [, page = '', sub = ''] = path.split('/');
  if (page === 'leitor' || page === 'qr') { sub = page; page = 'ferramentas'; } // old links
  return { page: PAGES[page || 'home'] ? page || 'home' : 'home', sub, query: new URLSearchParams(qs) };
}

const main = h('main', { id: 'main', tabindex: '-1', style: 'outline:none' });
let renderId = 0;
async function render() {
  offs.forEach((off) => off()); offs = [];
  ctx.route = parse(); const my = ++renderId;
  document.title = `${TITLES[ctx.route.page]} · FLW Downloader`;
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

(async () => {
  document.body.prepend(h('a', { class: 'skip', href: '#main', onclick: (e) => { e.preventDefault(); main.focus(); } }, 'Saltar para o conteúdo'));
  try {
    // The server embeds the session, plan and jobs in the page: no round trips before the first screen.
    const boot = consumeBoot();
    const me = boot || await api('/api/auth/me');
    store.user = me.user; store.platforms = me.platforms; store.settings = me.settings; store.company = boot?.company || null;
    if (me.settings) applyThemePref(me.settings.theme);
    if (boot?.limits) { store.limits = boot.limits; emit('limits'); }
    await Promise.all([refreshJobs(boot?.jobs || null), boot?.limits ? null : loadLimits(), loadModels()]);
  } catch (e) { toast(e.message, 'bad'); }
  document.getElementById('boot-skel')?.remove();
  document.body.append(AppHeader(ctx), main, AppFooter(), CookieNotice());
  last = ctx.route.page; await render(); emit('user');
  on('user', () => { loadLimits(); });
  // Not needed for the first screen: fetched afterwards, in parallel.
  loadHealth().catch(() => {});
  setInterval(() => { if (document.visibilityState === 'visible') loadHealth().catch(() => {}); }, 5000);
})();
