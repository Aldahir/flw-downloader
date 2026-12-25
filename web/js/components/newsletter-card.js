import { h, icon, fill } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { store } from '../lib/store.js';
import { toast } from '../lib/toast.js';

// Newsletter sign-up: a compact card for the footer, and a wide one for the pages. With an account it is one click
// with the account's email, and it disappears when already subscribed.
function form(onOk) {
  const input = h('input', { class: 'input', type: 'email', placeholder: 'o-teu@email.com', 'aria-label': 'Email para a newsletter', required: true, style: 'flex:1 1 180px' });
  const msg = h('p', { class: 'mut small', style: 'margin:6px 0 0', role: 'status' });
  return h('form', { onsubmit: async (e) => {
    e.preventDefault(); const b = e.submitter; if (b) b.disabled = true;
    try { await api('/api/newsletter', { body: { email: input.value } }); msg.textContent = 'Inscrito! Podes cancelar quando quiseres.'; msg.className = 'small ok'; input.value = ''; toast('Inscrição feita.'); onOk?.(); }
    catch (er) { msg.textContent = er.message; msg.className = 'small bad'; } finally { if (b) b.disabled = false; }
  } }, h('div', { class: 'row', style: 'margin-top:8px' }, input, h('button', { class: 'btn sm', type: 'submit' }, icon('mail'), 'Subscrever')), msg);
}
export const NewsletterCard = () => h('div', { class: 'news-card' }, h('h3', {}, 'Novidades por email'), h('p', { class: 'mut small' }, 'Uma ou outra novidade, sem spam.'), form());

export function NewsletterBanner(ctx) {
  const el = h('section', { class: 'news-banner card', 'aria-label': 'Newsletter' });
  const intro = () => h('div', {}, h('h2', {}, icon('mail'), ' Recebe as novidades'), h('p', { class: 'mut' }, 'Funções novas e dicas, de vez em quando. Cancelas com um clique.'));
  async function draw() {
    if (!store.user) { el.hidden = false; return fill(el, intro(), form()); }
    let sub = true; try { sub = (await api('/api/me/newsletter')).subscribed; } catch { /* keep it hidden */ }
    el.hidden = sub; if (sub) return undefined;
    return fill(el, intro(), h('button', { class: 'btn', onclick: async (e) => { e.currentTarget.disabled = true; try { await api('/api/me/newsletter', { method: 'PUT', body: { subscribed: true } }); toast(`Subscreveste com ${store.user.email}.`); } catch (er) { toast(er.message, 'bad'); } draw(); } }, icon('mail'), `Subscrever com ${store.user.email}`));
  }
  el.hidden = true; ctx.on('user', draw); draw();
  return el;
}
