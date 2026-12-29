import { h, fill, icon } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { store, on } from '../lib/store.js';
import { isActive } from '../lib/format.js';
import { signOut } from '../lib/session.js';
import { setTheme, currentTheme } from '../lib/theme.js';
import { toast } from '../lib/toast.js';
import { openAuth } from './auth-dialog.js';
import { Avatar } from './avatar.js';

const TOOL_LINKS = [
  ['leitor', 'play', 'Leitor de vídeo', 'Abre um ficheiro ou um link'],
  ['mp3', 'refresh-cw', 'Converter para MP3', 'De um ficheiro teu'],
  ['qr', 'qr-code', 'Códigos QR', 'Texto, link, Wi-Fi, contacto…'],
  ['leitor-qr', 'scan-line', 'Leitor de QR', 'Pela câmara, imagem ou PDF'],
];

export function AppHeader(ctx) {
  const nav = h('nav', { class: 'nav', id: 'nav', 'aria-label': 'Principal' });
  const burger = h('button', { class: 'icon-btn burger', 'aria-label': 'Abrir menu', 'aria-expanded': 'false', 'aria-controls': 'nav', onclick: () => { const o = nav.classList.toggle('open'); burger.setAttribute('aria-expanded', String(o)); } }, icon('menu'));
  const right = h('div', { class: 'tools-right' });
  const brand = store.site.brand || 'FLW Downloader';
  const root = h('header', { class: 'top' }, h('div', { class: 'wrap' },
    h('a', { class: 'logo', href: '#/', 'aria-label': `${brand}, início` }, h('span', { class: 'dots', 'aria-hidden': 'true' }, h('i'), h('i'), h('i'), h('i')), h('span', {}, h('span', { class: 'hl' }, brand))),
    nav, right, burger));

  let open = ''; // 'tools' | 'user' | 'bell'
  let notices = { items: [], unread: 0 };
  const draw = () => { drawNav(); drawRight(); };
  const close = () => { open = ''; nav.classList.remove('open'); burger.setAttribute('aria-expanded', 'false'); draw(); };
  const toggle = (what) => (e) => { e.stopPropagation(); open = open === what ? '' : what; draw(); };

  function drawNav() {
    const route = ctx.route.page;
    const link = (page, href, ic, text) => h('a', { href, 'aria-current': route === page ? 'page' : null, onclick: close }, icon(ic), text);
    const tools = h('div', { class: 'menu' },
      h('button', { class: 'nav-btn', 'aria-expanded': String(open === 'tools'), 'aria-haspopup': 'true', 'aria-current': route === 'ferramentas' ? 'page' : null, onclick: toggle('tools') }, icon('wrench'), 'Ferramentas', icon('chevron-down')),
      open === 'tools' ? h('div', { class: 'menu-pop' }, TOOL_LINKS.map(([id, ic, t, d]) => h('a', { href: `#/ferramentas/${id}`, onclick: close }, icon(ic), h('span', {}, t, h('small', {}, d))))) : null);
    fill(nav, link('home', '#/', 'download', 'Transferir'), link('historico', '#/historico', 'history', 'Histórico'), link('api', '#/api', 'code', 'API'), tools, link('precos', '#/precos', 'zap', 'Preços'), link('app', '#/app', 'phone', 'App'));
  }

  async function loadNotices() {
    try { notices = store.user ? await api('/api/notifications') : { items: [], unread: 0 }; } catch { return; }
    drawRight();
  }
  async function readNotices() {
    const ids = notices.items.filter((n) => !n.read).map((n) => n.id);
    if (!ids.length) return;
    try { await api('/api/notifications/read', { body: { ids } }); notices.unread = 0; notices.items.forEach((n) => { n.read = true; }); drawRight(); }
    catch (e) { toast(e.message, 'bad'); }
  }

  const themeIcon = () => icon(currentTheme() === 'dark' ? 'sun' : 'moon');
  const themeName = () => (currentTheme() === 'dark' ? 'Tema claro' : 'Tema escuro');
  const flip = () => { setTheme(currentTheme() === 'dark' ? 'light' : 'dark'); drawRight(); };

  function drawRight() {
    const active = [...store.jobs.values()].filter(isActive).length;
    const u = store.user;
    if (!u) return fill(right, h('div', { class: 'row', style: 'gap:6px' },
      h('button', { class: 'icon-btn', 'aria-label': themeName(), onclick: flip }, themeIcon()),
      h('button', { class: 'btn sm', 'aria-label': 'Entrar', onclick: () => openAuth() }, icon('user'), h('span', { class: 'btn-label' }, 'Entrar'))));
    const bell = h('div', { class: 'menu' },
      h('button', { class: 'icon-btn', 'aria-label': `Avisos${notices.unread ? `, ${notices.unread} por ler` : ''}`, 'aria-expanded': String(open === 'bell'), onclick: (e) => { toggle('bell')(e); if (open === 'bell') readNotices(); } }, icon('bell'), notices.unread ? h('span', { class: 'badge' }, notices.unread) : null),
      open === 'bell' ? h('div', { class: 'menu-pop right notices' },
        active ? h('a', { href: '#/historico', onclick: close }, icon('download'), `${active} transferência${active === 1 ? '' : 's'} em curso`) : null,
        notices.items.length ? notices.items.map((n) => h('div', { class: 'notice' }, h('b', {}, n.title), h('p', {}, n.body), h('small', { class: 'mut' }, n.date))) : h('p', { class: 'mut notice' }, 'Sem avisos.')) : null);
    fill(right, bell, h('div', { class: 'menu' },
      h('button', { class: 'avatar-btn', 'aria-label': `Conta de ${u.name}`, 'aria-expanded': String(open === 'user'), 'aria-haspopup': 'true', onclick: toggle('user') }, Avatar(u, 44)),
      open === 'user' ? h('div', { class: 'menu-pop right' },
        h('div', { class: 'who' }, h('b', {}, u.name), h('small', { class: 'mut' }, u.email)),
        h('a', { href: '#/conta', onclick: close }, icon('user'), 'O meu perfil'),
        h('a', { href: '#/conta/subscricao', onclick: close }, icon('zap'), 'Subscrição'),
        h('a', { href: '#/conta/seguranca', onclick: close }, icon('lock-keyhole'), 'Segurança'),
        h('button', { onclick: flip }, themeIcon(), themeName()),
        h('button', { onclick: async () => { open = ''; await signOut(); location.hash = '#/'; } }, icon('log-out'), 'Sair')) : null));
  }

  // O progresso chega várias vezes: só redesenha quando muda o número de transferências ativas.
  let lastActive = -1;
  const onJobs = () => { const n = [...store.jobs.values()].filter(isActive).length; if (n !== lastActive) { lastActive = n; drawRight(); } };
  let lastUser = null;
  on('jobs', onJobs);
  on('user', () => { if (lastUser !== store.user?.id) { lastUser = store.user?.id; loadNotices(); } drawRight(); });
  on('route', () => { open = ''; draw(); loadNotices(); });
  document.addEventListener('click', (e) => { if (open && !e.target.closest('.menu')) { open = ''; draw(); } });
  document.addEventListener('keydown', (e) => { if (e.key === 'Escape' && (open || nav.classList.contains('open'))) close(); });
  draw();
  return root;
}
