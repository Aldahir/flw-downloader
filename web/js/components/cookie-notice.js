import { h, icon } from '../lib/dom.js';

// Cookie notice. The app only uses strictly necessary storage: the session cookie (when you sign in) and, in
// this browser, your theme and that you have seen this notice. No advertising or tracking cookies exist, so
// there is nothing to accept or refuse: the notice informs, and links to the Privacy Policy.
const KEY = 'flw-cookies-seen';
export const reopenCookieNotice = () => { try { localStorage.removeItem(KEY); } catch { /* storage blocked */ } document.querySelector('.cookie-notice')?.remove(); document.body.append(CookieNotice(true)); };

export function CookieNotice(force = false) {
  let seen = false; try { seen = localStorage.getItem(KEY) === '1'; } catch { /* storage blocked: show it */ }
  if (seen && !force) return document.createComment('cookies: aviso já visto');
  const el = h('section', { class: 'cookie-notice', role: 'region', 'aria-label': 'Aviso sobre cookies' },
    h('div', { class: 'cookie-text' }, h('b', {}, icon('shield-check'), ' Só cookies essenciais. '),
      'Usamos um cookie para manter a tua sessão quando entras na conta e guardamos o tema neste navegador. Não há publicidade nem rastreio. ',
      h('a', { href: '#/privacidade' }, 'Saber mais')),
    h('button', { class: 'btn sm', onclick: () => { try { localStorage.setItem(KEY, '1'); } catch { /* ignore */ } el.remove(); } }, 'Entendi'));
  return el;
}
