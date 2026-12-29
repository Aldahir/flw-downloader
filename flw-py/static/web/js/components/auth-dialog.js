import { h, icon } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { signIn } from '../lib/session.js';
import { toast } from '../lib/toast.js';

export const legalLinks = () => h('p', { class: 'dlg-legal' }, h('a', { href: '/p/privacidade', target: '_blank', rel: 'noopener' }, 'Política de privacidade'), h('a', { href: '/p/termos', target: '_blank', rel: 'noopener' }, 'Termos de utilização'));

// Entrar / criar conta. onDone corre depois de entrar (por exemplo, seguir para o pagamento).
export function openAuth(mode = 'login', onDone = null, prefill = '') {
  const dlg = h('dialog', { 'aria-labelledby': 'auth-title' }); document.body.append(dlg);
  const close = () => { dlg.close(); dlg.remove(); };
  const draw = () => {
    const reg = mode === 'register';
    const name = h('input', { class: 'input', autocomplete: 'name', maxlength: 60, required: reg });
    const email = h('input', { class: 'input', type: 'email', autocomplete: 'email', required: true, value: prefill });
    const pw = h('input', { class: 'input', type: 'password', autocomplete: reg ? 'new-password' : 'current-password', required: true, minlength: reg ? 8 : null, maxlength: 200 });
    const err = h('p', { class: 'msg bad', role: 'alert', hidden: true });
    const submit = h('button', { class: 'btn', type: 'submit' }, reg ? 'Criar conta' : 'Entrar');
    const eye = h('button', { class: 'icon-btn', type: 'button', 'aria-label': 'Mostrar palavra-passe', onclick: () => { const s = pw.type === 'password'; pw.type = s ? 'text' : 'password'; eye.setAttribute('aria-label', s ? 'Esconder palavra-passe' : 'Mostrar palavra-passe'); } }, icon('eye'));
    const tab = (value, label) => h('button', { type: 'button', role: 'tab', 'aria-selected': String(mode === value), onclick: () => { prefill = email.value; mode = value; draw(); } }, label);
    const form = h('form', { class: 'sheet', onsubmit: async (e) => {
      e.preventDefault(); submit.disabled = true; err.hidden = true;
      try {
        const r = await api(reg ? '/api/auth/register' : '/api/auth/login', { body: { name: name.value, email: email.value, password: pw.value, label: 'Navegador (web)' } });
        await signIn(r); close(); toast(`Olá, ${r.user.name}.`); onDone?.();
      } catch (er) { err.textContent = er.message; err.hidden = false; submit.disabled = false; }
    } },
      h('div', { class: 'sheet-head' }, h('h2', { id: 'auth-title' }, reg ? 'Criar conta' : 'Entrar'), h('button', { class: 'icon-btn dark', type: 'button', 'aria-label': 'Fechar', onclick: close }, icon('x'))),
      h('div', { class: 'tabs2', role: 'tablist' }, tab('login', 'Entrar'), tab('register', 'Criar conta')),
      reg ? h('label', { class: 'field' }, h('span', {}, 'Nome'), name) : null,
      h('label', { class: 'field' }, h('span', {}, 'Email'), email),
      h('label', { class: 'field' }, h('span', {}, reg ? 'Palavra-passe (mínimo 8 caracteres)' : 'Palavra-passe'), h('div', { class: 'pw' }, pw, eye)),
      err, submit,
      reg ? null : h('button', { class: 'linkish', type: 'button', style: 'justify-self:start', onclick: async () => { const { openRecover } = await import('./recover-dialog.js'); close(); openRecover(email.value, onDone); } }, 'Esqueceste a palavra-passe?'),
      reg ? h('p', { class: 'mut small' }, 'Ao criares conta aceitas os Termos de utilização e a Política de privacidade.') : h('p', { class: 'mut small' }, 'A sessão fica guardada neste navegador até saíres.'),
      legalLinks());
    dlg.replaceChildren(form); (reg ? name : email).focus();
  };
  dlg.addEventListener('cancel', () => setTimeout(() => dlg.remove(), 0));
  dlg.showModal(); draw();
}
