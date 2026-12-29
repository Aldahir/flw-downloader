import { h } from './lib/dom.js';
import { store, on, emit, prefs } from './lib/store.js';
import { api } from './lib/api.js';
import { restore } from './lib/session.js';
import { loadLimits, isPro } from './lib/limits.js';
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
  app: () => import('./pages/app.js').then((m) => m.AppPage),
};
const TITLES = { home: 'Transferir', historico: 'Histórico', api: 'API', conta: 'O meu perfil', ferramentas: 'Ferramentas', precos: 'Preços', contacto: 'Contacto', app: 'App para Android' };
// Descrição de cada página, para quem indexa ou guarda a ligação.
const DESCRIPTIONS = {
  home: 'Descarrega vídeos e áudio de várias plataformas, converte para MP3 e cria códigos QR.',
  historico: 'O histórico dos teus downloads no FLW Downloader.',
  api: 'A API do FLW Downloader: a mesma que a app usa.',
  conta: 'A tua conta, subscrição e segurança no FLW Downloader.',
  ferramentas: 'Leitor de vídeo, conversão para MP3, códigos QR e leitor de QR.',
  precos: 'Planos e preços do FLW Downloader, em Kwanzas.',
  contacto: 'Fala connosco: dúvidas, reclamações, devoluções e denúncias.',
  app: 'Descarrega a app Android do FLW Downloader.',
};
// Páginas que mudam com a sessão: redesenham-se quando se entra ou sai.
const PER_USER = ['historico', 'conta', 'precos', 'ferramentas'];
// /app é o endereço de partilha da página de download.
if (location.pathname === '/app' && !location.hash) history.replaceState(null, '', '/#/app');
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
  document.querySelector('meta[name="description"]')?.setAttribute('content', DESCRIPTIONS[ctx.route.page]);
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
// Contagens coletivas, com os mesmos nomes da app. Sem sessão, só se conta a visita a quem aceitou os cookies.
const SCREEN = { historico: 'downloads', conta: 'settings' };
let reported = 0;
function track() {
  const screen = SCREEN[ctx.route.page] || ctx.route.page;
  if (!store.user) return void api('/api/site/visit', { body: { screen } }).catch(() => {});
  const events = [{ event: 'screen', value: screen }];
  if (reported !== store.user.id) {
    reported = store.user.id;
    events.push({ event: 'theme', value: prefs().theme === 'light' || prefs().theme === 'dark' ? prefs().theme : 'system' },
      { event: 'locale', value: 'pt' }, { event: 'audio_mode', value: prefs().kind === 'audio' ? 'audio' : 'video' });
  }
  api('/api/app/events', { body: { events } }).catch(() => {});
}
// AdSense: só com o aviso de cookies aceite, e não a quem tem plano pago (se assim estiver definido).
let googleLoaded = false;
function google(config, hideForPaid) {
  if (!config || googleLoaded || !/flw_consent=accept_ads(;|$)/.test(document.cookie) || (hideForPaid && isPro())) return;
  googleLoaded = true;
  document.head.append(h('script', { async: true, crossorigin: 'anonymous', src: `https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=${config.client}` }));
  for (const box of document.querySelectorAll('[data-google]')) {
    box.hidden = false;
    box.append(h('ins', { class: 'adsbygoogle', style: 'display:block', 'data-ad-client': config.client, 'data-ad-slot': box.dataset.google, 'data-ad-format': 'horizontal', 'data-full-width-responsive': 'true' }));
    (window.adsbygoogle ||= []).push({});
  }
}
// Anúncios por baixo do cabeçalho no início e no histórico, a rodar.
function carousel(hideForPaid) {
  const box = document.getElementById('carousel');
  if (!box) return () => {};
  const items = [...box.querySelectorAll('.ad')], dots = box.querySelector('.carousel-dots');
  let at = 0;
  const show = (n) => { at = (n + items.length) % items.length; items.forEach((el, i) => { el.hidden = i !== at; }); [...dots.children].forEach((el, i) => el.setAttribute('aria-current', String(i === at))); };
  if (items.length > 1) {
    dots.append(...items.map((_, i) => h('button', { type: 'button', 'aria-label': `Anúncio ${i + 1}`, onclick: () => show(i) })));
    setInterval(() => { if (!box.matches(':hover, :focus-within') && !document.hidden) show(at + 1); }, 5000);
  }
  show(0);
  return () => { box.hidden = !['home', 'historico'].includes(ctx.route.page) || (hideForPaid && isPro()); };
}

(async () => {
  const boot = JSON.parse(document.getElementById('boot').textContent);
  store.site = boot.site; store.plans = boot.plans;
  if (prefs().theme) applyThemePref(prefs().theme);
  try { await restore(); } catch (e) { toast(e.message, 'bad'); }
  document.getElementById('boot-skel')?.remove();
  document.getElementById('app').append(AppHeader(ctx));
  const ads = carousel(boot.hideAdsForPaid);
  on('route', ads); on('limits', ads);
  const adsense = () => google(boot.google, boot.hideAdsForPaid);
  addEventListener('flw:consent', adsense); adsense();
  document.getElementById('app-main').append(main);
  last = ctx.route.page; await render(); emit('user');
  let who = store.user?.id;
  on('user', () => { if (who === store.user?.id) return; who = store.user?.id; if (PER_USER.includes(ctx.route.page)) render(); });
  on('finished', () => { loadLimits(); });
  on('route', track); track();
})();
