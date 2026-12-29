import { h, icon, fill } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { toast } from '../lib/toast.js';
import { legalLinks } from './auth-dialog.js';

// Recover the password in three steps: choose email or SMS, type the 6-digit code, choose a new password.
export function openRecover(email = '', onDone = null) {
  const dlg = h('dialog', { 'aria-labelledby': 'rec-title' }); document.body.append(dlg);
  let channel = 'email', token = null, timer = null; let channels = { email: true, sms: false };
  const close = () => { clearInterval(timer); dlg.close(); dlg.remove(); };
  dlg.addEventListener('cancel', () => setTimeout(() => { clearInterval(timer); dlg.remove(); }, 0));
  const err = h('p', { class: 'msg bad', role: 'alert', hidden: true });
  const fail = (m) => { err.textContent = m; err.hidden = false; };
  const step = (n, title, onsubmit, ...body) => {
    clearInterval(timer); err.hidden = true;
    dlg.replaceChildren(h('form', { class: 'sheet', onsubmit: async (e) => { e.preventDefault(); err.hidden = true; const b = e.submitter || dlg.querySelector('[type=submit]'); b.disabled = true; try { await onsubmit(); } catch (er) { fail(er.message); } finally { b.disabled = false; } } },
      h('div', { class: 'sheet-head' }, h('div', {}, h('p', { class: 'mut small', style: 'margin:0' }, `Passo ${n} de 3`), h('h2', { id: 'rec-title' }, title)), h('button', { class: 'icon-btn dark', type: 'button', 'aria-label': 'Fechar', onclick: close }, icon('x'))),
      body, legalLinks()));
    dlg.querySelector('input:not([type=radio])')?.focus();
  };
  const send = () => api('/api/auth/forgot-password', { body: { email, channel } });

  function askEmail() {
    const em = h('input', { class: 'input', type: 'email', autocomplete: 'email', required: true, value: email });
    const opt = (v, ic, title, sub) => h('label', { class: `opt${channels[v] ? '' : ' locked'}` }, h('span', { class: 'oi' }, icon(ic)), h('span', {}, h('b', {}, title), h('div', { class: 'mut small' }, channels[v] ? sub : 'Ainda não disponível')), h('span', {}), h('input', { type: 'radio', name: 'rec-ch', value: v, checked: channel === v, disabled: !channels[v], onchange: () => { channel = v; } }));
    step(1, 'Recuperar palavra-passe', async () => { email = em.value.trim(); const r = await send(); askCode(r.minutes); },
      h('p', { class: 'mut', style: 'margin:0' }, 'Enviamos-te um código de 6 dígitos para escolheres uma nova palavra-passe.'),
      h('label', { class: 'field' }, h('span', {}, 'Email da conta'), em),
      h('div', { class: 'opts', role: 'radiogroup', 'aria-label': 'Como queres receber o código' }, opt('email', 'mail', 'Por email', 'Para o email da conta'), opt('sms', 'phone', 'Por SMS', 'Para o telefone guardado na conta')),
      err, h('button', { class: 'btn', type: 'submit' }, 'Enviar código'), back());
  }
  function askCode(minutes) {
    const code = h('input', { class: 'input otp', inputmode: 'numeric', autocomplete: 'one-time-code', pattern: '[0-9 ]{6,7}', maxlength: 7, required: true, 'aria-label': 'Código de 6 dígitos' });
    const again = h('button', { class: 'btn soft sm', type: 'button', disabled: true });
    const wait = () => { let s = 60; const tick = () => { again.textContent = s > 0 ? `Enviar outro código (${s} s)` : 'Enviar outro código'; again.disabled = s > 0; if (s-- <= 0) clearInterval(timer); }; clearInterval(timer); tick(); timer = setInterval(tick, 1000); };
    again.onclick = async () => { again.disabled = true; err.hidden = true; try { await send(); toast('Se a conta existir, enviámos outro código.'); } catch (e) { fail(e.message); } wait(); };
    step(2, 'Escreve o código', async () => { token = (await api('/api/auth/verify-reset-code', { body: { email, code: code.value } })).token; askPassword(); },
      h('p', { class: 'mut', style: 'margin:0' }, channel === 'sms' ? 'Se a conta existir e tiver telefone, enviámos um SMS. ' : `Se existir uma conta com ${email}, enviámos um email. Vê também o spam. `, `O código vale ${minutes} minutos.`),
      h('label', { class: 'field' }, h('span', {}, 'Código'), code), err, h('button', { class: 'btn', type: 'submit' }, 'Confirmar código'),
      h('div', { class: 'row' }, again, h('button', { class: 'btn soft sm', type: 'button', onclick: askEmail }, 'Mudar email ou meio')));
    wait();
  }
  function askPassword() {
    const a = h('input', { class: 'input', type: 'password', autocomplete: 'new-password', required: true, minlength: 8, maxlength: 200 }), b = h('input', { class: 'input', type: 'password', autocomplete: 'new-password', required: true });
    step(3, 'Nova palavra-passe', async () => {
      if (a.value !== b.value) throw new Error('As palavras-passe não são iguais.');
      await api('/api/auth/reset-password', { body: { token, password: a.value } }); close(); toast('Palavra-passe alterada. Já podes entrar.'); back2();
    }, h('label', { class: 'field' }, h('span', {}, 'Nova palavra-passe (mínimo 8 caracteres)'), a), h('label', { class: 'field' }, h('span', {}, 'Repete a palavra-passe'), b),
      h('p', { class: 'mut small', style: 'margin:0' }, 'Por segurança, terminamos as sessões abertas nos outros aparelhos.'), err, h('button', { class: 'btn', type: 'submit' }, 'Guardar e voltar a Entrar'));
  }
  const back2 = () => import('./auth-dialog.js').then((m) => m.openAuth('login', onDone, email));
  const back = () => h('button', { class: 'btn soft sm', type: 'button', onclick: () => { close(); back2(); } }, 'Voltar a Entrar');

  fill(dlg, h('div', { class: 'sheet' }, h('p', { class: 'mut' }, 'A carregar…'))); dlg.showModal();
  api('/api/auth/recover').then((c) => { channels = c; if (!c.email && c.sms) channel = 'sms'; }).catch(() => {}).finally(() => { if (!dlg.isConnected) return; askEmail(); if (!channels.email && !channels.sms) fail('A recuperação ainda não está disponível neste site. Contacta-nos.'); });
}
