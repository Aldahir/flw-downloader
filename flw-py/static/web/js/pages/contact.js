import { h, icon, fill } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { store } from '../lib/store.js';
import { openAuth } from '../components/auth-dialog.js';

const KINDS = [['contact', 'message-circle', 'Contacto', 'Dúvidas e sugestões'], ['complaint', 'circle-alert', 'Reclamação', 'Algo correu mal'], ['refund', 'refresh-cw', 'Devolução', 'Pedir o dinheiro de volta'], ['report', 'shield-check', 'Denúncia', 'Conteúdo ou abuso']];

export function ContactPage(ctx) {
  const root = h('div', { class: 'wrap' });
  let kind = KINDS.some((k) => k[0] === ctx.route.sub) ? ctx.route.sub : 'contact';
  const keep = { subject: '', message: '' };
  const head = h('div', { class: 'page-head' }, h('h1', {}, 'Fala connosco'), h('p', {}, 'Recebes um número e respondemos para o teu email.'));
  function draw() {
    if (!store.user) return fill(root, head, h('div', { class: 'card empty' }, h('p', {}, 'Para nos enviares uma mensagem, entra na tua conta.'), h('button', { class: 'btn', onclick: () => openAuth() }, icon('user'), 'Entrar ou criar conta')));
    const subject = h('input', { class: 'input', required: true, maxlength: 200, value: keep.subject, oninput: (e) => { keep.subject = e.target.value; } });
    const message = h('textarea', { class: 'input', required: true, rows: 7, minlength: 10, maxlength: 4000, value: keep.message, oninput: (e) => { keep.message = e.target.value; } });
    const err = h('p', { class: 'msg bad', role: 'alert', hidden: true });
    const send = h('button', { class: 'btn', type: 'submit' }, icon('mail'), 'Enviar');
    fill(root, head, h('form', { class: 'card sheet', onsubmit: async (e) => {
      e.preventDefault(); send.disabled = true; err.hidden = true;
      try {
        const r = await api('/api/contact', { body: { kind, name: store.user.name, email: store.user.email, subject: subject.value, message: message.value } });
        keep.subject = keep.message = ''; const ok = h('h2', { tabindex: '-1' }, icon('badge-check'), ' Recebemos a tua mensagem');
        fill(root, head, h('div', { class: 'card sheet' }, ok, h('p', {}, 'O teu número é ', h('b', {}, r.id), '.'), h('button', { class: 'btn soft', style: 'justify-self:start', onclick: draw }, 'Enviar outra'))); ok.focus();
      } catch (er) { err.textContent = er.message; err.hidden = false; send.disabled = false; }
    } },
      h('h2', { id: 'ct-kind', style: 'margin:0;font-size:1.2rem' }, 'Qual é o assunto?'),
      h('div', { class: 'opts', role: 'radiogroup', 'aria-labelledby': 'ct-kind' }, KINDS.map(([v, ic, t, d]) => h('label', { class: 'opt' }, h('span', { class: 'oi' }, icon(ic)), h('span', {}, h('b', {}, t), h('div', { class: 'mut small' }, d)), h('span', {}), h('input', { type: 'radio', name: 'kind', value: v, checked: kind === v, onchange: () => { kind = v; } })))),
      h('p', { class: 'mut small', style: 'margin:0' }, `Enviado por ${store.user.name} (${store.user.email}).`),
      h('label', { class: 'field' }, h('span', {}, 'Assunto'), subject), h('label', { class: 'field' }, h('span', {}, 'Mensagem'), message), err,
      h('p', { class: 'mut small', style: 'margin:0' }, 'Usamos estes dados só para te responder. ', h('a', { href: '/p/privacidade' }, 'Política de privacidade')), send));
  }
  ctx.on('user', draw); draw();
  return root;
}
