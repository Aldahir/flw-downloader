import { h, icon } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { store, emit } from '../lib/store.js';
import { resetJobs, refreshJobs } from '../lib/jobs-sync.js';
import { toast } from '../lib/toast.js';
import { applyThemePref } from '../lib/theme.js';

// Sign in / create account. The server answers with an HttpOnly session cookie; the page never sees the token.
// onDone runs after a successful sign-in or sign-up (e.g. continue to the checkout).
export const legalLinks = () => h('p', { class: 'dlg-legal' }, h('a', { href: '#/privacidade', target: '_blank', rel: 'noopener' }, 'Política de privacidade'), h('a', { href: '#/termos', target: '_blank', rel: 'noopener' }, 'Termos de uso'));

export function openAuth(mode = 'login', onDone = null, prefill = '') {
  const dlg = h('dialog', { 'aria-labelledby': 'auth-title' }); document.body.append(dlg);
  const close = () => { dlg.close(); dlg.remove(); };
  async function signedIn(r) {
    store.user = r.user; if (r.settings) { store.settings = r.settings; applyThemePref(r.settings.theme); } resetJobs(); await refreshJobs(); emit('user'); close(); onDone?.();
    toast(`Olá, ${r.user.name}.`);
  }
  // New account: the 6-digit code sent by email.
  function askCode(email, password, newsletter) {
    const code = h('input', { class: 'input otp', inputmode: 'numeric', autocomplete: 'one-time-code', pattern: '[0-9 ]{6,7}', maxlength: 7, required: true, 'aria-label': 'Código de 6 dígitos' });
    const err = h('p', { class: 'msg bad', role: 'alert', hidden: true }); const go = h('button', { class: 'btn', type: 'submit' }, 'Ativar conta');
    const again = h('button', { class: 'btn soft sm', type: 'button', onclick: async () => { again.disabled = true; await api('/api/auth/login', { body: { email, password } }).catch(() => {}); toast('Enviámos outro código, se o último já tiver mais de 1 minuto.'); setTimeout(() => { again.disabled = false; }, 60_000); } }, 'Enviar outro código');
    dlg.replaceChildren(h('form', { class: 'sheet', onsubmit: async (e) => { e.preventDefault(); go.disabled = true; err.hidden = true; try { await signedIn(await api('/api/auth/activate', { body: { email, password, code: code.value, newsletter } })); } catch (er) { err.textContent = er.message; err.hidden = false; go.disabled = false; } } },
      h('div', { class: 'sheet-head' }, h('h2', { id: 'auth-title' }, 'Ativa a tua conta'), h('button', { class: 'icon-btn dark', type: 'button', 'aria-label': 'Fechar', onclick: close }, icon('x'))),
      h('p', { class: 'mut', style: 'margin:0' }, `Enviámos um código para ${email}. Vê também o spam. Vale 30 minutos.`),
      h('label', { class: 'field' }, h('span', {}, 'Código'), code), err, go,
      h('div', { class: 'row' }, again, h('button', { class: 'btn soft sm', type: 'button', onclick: () => { prefill = email; mode = 'register'; draw(); } }, 'Corrigir o email')), legalLinks()));
    code.focus();
  }
  const draw = () => {
    const reg = mode === 'register';
    const name = h('input', { class: 'input', id: 'au-name', autocomplete: 'name', maxlength: 60 });
    const email = h('input', { class: 'input', id: 'au-email', type: 'email', autocomplete: 'email', required: true, value: prefill });
    const news = h('input', { type: 'checkbox' });
    const pw = h('input', { class: 'input', id: 'au-pw', type: 'password', autocomplete: reg ? 'new-password' : 'current-password', required: true, minlength: reg ? 8 : null });
    const err = h('p', { class: 'msg bad', role: 'alert', hidden: true });
    const submit = h('button', { class: 'btn', type: 'submit' }, reg ? 'Criar conta' : 'Entrar');
    const eye = h('button', { class: 'icon-btn', type: 'button', 'aria-label': 'Mostrar palavra-passe', onclick: () => { const s = pw.type === 'password'; pw.type = s ? 'text' : 'password'; eye.setAttribute('aria-label', s ? 'Esconder palavra-passe' : 'Mostrar palavra-passe'); } }, icon('eye'));
    const form = h('form', { class: 'sheet', onsubmit: async (e) => {
      e.preventDefault(); submit.disabled = true; err.hidden = true;
      try {
        const r = await api(reg ? '/api/auth/register' : '/api/auth/login', { body: { name: name.value, email: email.value, password: pw.value, newsletter: reg && news.checked } });
        if (r.activate) return askCode(email.value.trim(), pw.value, news.checked);
        await signedIn(r);
      } catch (er) { if (er.activate) return askCode(email.value.trim(), pw.value, false); err.textContent = er.message; err.hidden = false; submit.disabled = false; }
    } },
      h('div', { class: 'sheet-head' }, h('h2', { id: 'auth-title' }, reg ? 'Criar conta' : 'Entrar'), h('button', { class: 'icon-btn dark', type: 'button', 'aria-label': 'Fechar', onclick: close }, icon('x'))),
      h('div', { class: 'tabs2', role: 'tablist' },
        h('button', { type: 'button', role: 'tab', 'aria-selected': String(!reg), onclick: () => { prefill = email.value; mode = 'login'; draw(); } }, 'Entrar'),
        h('button', { type: 'button', role: 'tab', 'aria-selected': String(reg), onclick: () => { prefill = email.value; mode = 'register'; draw(); } }, 'Criar conta')),
      reg ? h('label', { class: 'field' }, h('span', {}, 'Nome'), name) : null,
      h('label', { class: 'field' }, h('span', {}, 'Email'), email),
      h('label', { class: 'field' }, h('span', {}, reg ? 'Palavra-passe (mínimo 8 caracteres)' : 'Palavra-passe'), h('div', { class: 'pw' }, pw, eye)),
      reg ? h('label', { class: 'chk' }, news, 'Quero receber novidades por email') : null,
      err, submit,
      reg ? null : h('button', { class: 'linkish', type: 'button', style: 'justify-self:start', onclick: async () => { const { openRecover } = await import('./recover-dialog.js'); close(); openRecover(email.value, onDone); } }, 'Esqueceste a palavra-passe?'),
      h('p', { class: 'mut small' }, reg ? 'Ao criares conta aceitas os Termos de uso e a Política de privacidade.' : 'A sessão fica guardada num cookie essencial durante 30 dias.'),
      legalLinks());
    dlg.replaceChildren(form); (reg ? name : email).focus();
  };
  dlg.addEventListener('cancel', () => setTimeout(() => dlg.remove(), 0));
  draw(); dlg.showModal();
}
