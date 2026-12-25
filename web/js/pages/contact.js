import { h, icon, fill } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { store } from '../lib/store.js';
import { openAuth } from '../components/auth-dialog.js';

const KINDS = [['contact', 'message-circle', 'Contacto', 'Dúvidas e sugestões'], ['complaint', 'circle-alert', 'Reclamação', 'Algo correu mal'], ['refund', 'refresh-cw', 'Reclamação com devolução', 'Pedir o dinheiro de volta']];

export function ContactPage(ctx) {
  const root = h('div', { class: 'wrap' });
  let kind = KINDS.some((k) => k[0] === ctx.route.sub) ? ctx.route.sub : 'contact';
  const keep = { subject: '', message: '', name: '', email: '' };
  const head = h('div', { class: 'page-head' }, h('h1', {}, 'Fala connosco'), h('p', {}, 'Recebes um número e respondemos para o teu email.'));
  async function draw() {
    const f = (k, props, label) => { const el = h(props.tag || 'input', { class: 'input', required: true, ...props, tag: null, value: keep[k], oninput: (e) => { keep[k] = e.target.value; } }); return [el, h('label', { class: 'field' }, h('span', {}, label), el)]; };
    const [name, nameF] = f('name', { maxlength: 60, autocomplete: 'name' }, 'Nome'), [email, emailF] = f('email', { type: 'email', maxlength: 200, autocomplete: 'email' }, 'Email');
    const [subject, subjectF] = f('subject', { maxlength: 120 }, 'Assunto'), [message, messageF] = f('message', { tag: 'textarea', rows: 7, minlength: 10, maxlength: 4000 }, 'Mensagem');
    const trap = h('input', { name: 'website', tabindex: '-1', autocomplete: 'off' }); const err = h('p', { class: 'msg bad', role: 'alert', hidden: true });
    let pay = null, payF = null;
    if (kind === 'refund' && store.user) {
      const list = (await api('/api/me/payments').catch(() => ({ requests: [] }))).requests;
      pay = h('select', { class: 'input', required: true }, h('option', { value: '' }, list.length ? 'Escolhe o pagamento…' : 'Ainda não tens pagamentos'), list.map((r) => h('option', { value: r.reference }, `${r.reference} · ${r.amountKz} Kz · ${new Date(r.createdAt).toLocaleDateString('pt-PT')}`)));
      payF = h('label', { class: 'field' }, h('span', {}, 'Pagamento'), pay);
    }
    const send = h('button', { class: 'btn', type: 'submit' }, icon('mail'), 'Enviar');
    fill(root, head, h('form', { class: 'card sheet', onsubmit: async (e) => {
      e.preventDefault(); send.disabled = true; err.hidden = true;
      try {
        const r = await api('/api/contact', { body: { kind, name: name.value, email: email.value, subject: subject.value, message: message.value, reference: pay?.value, website: trap.value } });
        keep.subject = keep.message = ''; const ok = h('h2', { tabindex: '-1' }, icon('badge-check'), ' Recebemos a tua mensagem');
        fill(root, head, h('div', { class: 'card sheet' }, ok, h('p', {}, 'O teu número é ', h('b', {}, r.id), r.mail ? '. Enviámos a confirmação por email.' : '. Guarda-o.'), h('button', { class: 'btn soft', style: 'justify-self:start', onclick: draw }, 'Enviar outra'))); ok.focus();
      } catch (er) { err.textContent = er.message; err.hidden = false; send.disabled = false; }
    } },
      h('h2', { id: 'ct-kind', style: 'margin:0;font-size:1.2rem' }, 'Qual é o assunto?'),
      h('div', { class: 'opts', role: 'radiogroup', 'aria-labelledby': 'ct-kind' }, KINDS.map(([v, ic, t, d]) => h('label', { class: 'opt' }, h('span', { class: 'oi' }, icon(ic)), h('span', {}, h('b', {}, t), h('div', { class: 'mut small' }, d)), h('span', {}), h('input', { type: 'radio', name: 'kind', value: v, checked: kind === v, onchange: () => { kind = v; draw(); } })))),
      kind === 'refund' && !store.user ? h('p', { class: 'msg warn' }, 'Para pedires uma devolução, ', h('button', { class: 'linkish', type: 'button', onclick: () => openAuth() }, 'entra na tua conta'), '.') : [
        store.user ? h('p', { class: 'mut small', style: 'margin:0' }, `Enviado por ${store.user.name} (${store.user.email}).`) : [nameF, emailF], payF, subjectF, messageF,
        h('div', { class: 'sr-only', 'aria-hidden': 'true' }, trap), err,
        h('p', { class: 'mut small', style: 'margin:0' }, 'Usamos estes dados só para te responder. ', h('a', { href: '#/privacidade' }, 'Política de privacidade'), kind === 'refund' ? [' · ', h('a', { href: '#/reembolsos' }, 'Política de reembolso')] : null), send]));
    if (store.user) { name.required = email.required = false; }
  }
  ctx.on('user', draw); draw();
  return root;
}
