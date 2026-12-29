import { h, fill, icon } from '../lib/dom.js';
import { api, setToken } from '../lib/api.js';
import { sessionEnded } from '../lib/session.js';
import { toast } from '../lib/toast.js';

const when = (t) => (t ? new Date(t).toLocaleString('pt-PT', { dateStyle: 'short', timeStyle: 'short' }) : 'nunca');
// Identificador da sessão deste navegador, lido da própria chave.
const thisJti = () => { try { return JSON.parse(atob(localStorage.getItem('flw-token').split('.')[1].replace(/-/g, '+').replace(/_/g, '/'))).jti; } catch { return ''; } };
const form = (onsubmit, ...kids) => h('form', { class: 'card sheet', style: 'gap:14px', onsubmit: (e) => { e.preventDefault(); onsubmit(); } }, ...kids);
const field = (label, el) => h('label', { class: 'field' }, h('span', {}, label), el);
const password = (auto) => h('input', { class: 'input', type: 'password', autocomplete: auto, required: true, maxlength: 200 });
const say = (el, ok, text) => { el.className = `msg ${ok ? 'ok' : 'bad'}`; el.textContent = text; el.hidden = false; };

// Sessões e chaves (são a mesma coisa nesta API: cada entrada cria uma chave).
export function SessionList() {
  const box = h('div', { class: 'card' });
  async function load() {
    try {
      const { keys } = await api('/api/auth/keys');
      const mine = thisJti();
      const live = keys.filter((k) => !Number(k.is_revoked));
      fill(box, h('h3', {}, 'Sessões e chaves ativas'), h('p', { class: 'mut small' }, 'Cada vez que entras é criada uma chave. Termina as que não reconheces.'),
        h('ul', { class: 'files' }, live.map((k) => h('li', {}, h('div', {}, h('b', {}, k.label || 'Sessão', k.token_id === mine ? h('span', { class: 'pill ok', style: 'margin-left:8px' }, 'esta sessão') : null),
          h('div', { class: 'mut small' }, `Criada ${when(k.created_at)} · último uso ${when(k.last_used_at)}`)),
          k.token_id === mine ? null : h('button', { class: 'btn danger sm', onclick: async () => { try { await api(`/api/auth/keys/${k.token_id}`, { method: 'DELETE' }); toast('Sessão terminada.'); load(); } catch (e) { toast(e.message, 'bad'); } } }, 'Terminar')))));
    } catch (e) { fill(box, h('p', { class: 'msg bad' }, e.message)); }
  }
  load();
  return box;
}

function Questions() {
  const box = h('div', {});
  (async () => {
    try {
      const [{ questions }, mine] = await Promise.all([api('/api/app/config'), api('/api/account/questions')]);
      const picks = [0, 1, 2].map((i) => h('select', { class: 'input', required: true, 'aria-label': `Pergunta ${i + 1}` }, questions.map((q, n) => h('option', { value: q.id, selected: mine.selected[i] ? q.id === mine.selected[i] : n === i }, q.text))));
      const answers = [0, 1, 2].map((i) => h('input', { class: 'input', required: true, minlength: 2, maxlength: 100, autocomplete: 'off', 'aria-label': `Resposta ${i + 1}` }));
      const pw = password('current-password'); const msg = h('p', { class: 'msg', hidden: true });
      fill(box, form(async () => {
        try {
          await api('/api/account/questions', { method: 'PUT', body: { password: pw.value, items: picks.map((p, i) => ({ question: Number(p.value), answer: answers[i].value })) } });
          pw.value = ''; answers.forEach((a) => { a.value = ''; }); say(msg, true, 'Perguntas de segurança guardadas.');
        } catch (e) { say(msg, false, e.message); }
      }, h('h3', {}, 'Perguntas de segurança'), h('p', { class: 'mut small' }, mine.configured ? 'Já definidas. Preenche para as substituir.' : 'Servem para o apoio confirmar que a conta é tua.'),
        picks.map((p, i) => [field(`Pergunta ${i + 1}`, p), field('Resposta', answers[i])]), field('Palavra-passe atual', pw), msg,
        h('button', { class: 'btn sm', type: 'submit', style: 'justify-self:start' }, 'Guardar perguntas')));
    } catch (e) { fill(box, h('p', { class: 'msg bad' }, e.message)); }
  })();
  return box;
}

export function SecurityTab() {
  const cur = password('current-password'), nxt = password('new-password'); nxt.minLength = 8; const pm = h('p', { class: 'msg', hidden: true });
  const dpw = password('current-password'); const dm = h('p', { class: 'msg', hidden: true });
  const sessions = h('div', {}, SessionList());
  return h('div', { class: 'panel' }, h('h2', {}, 'Segurança'), sessions,
    form(async () => {
      try { await api('/api/auth/password', { body: { current_password: cur.value, new_password: nxt.value } }); cur.value = nxt.value = ''; say(pm, true, 'Palavra-passe alterada. As outras sessões foram terminadas.'); sessions.replaceChildren(SessionList()); }
      catch (e) { say(pm, false, e.message); }
    }, h('h3', {}, 'Mudar palavra-passe'), field('Palavra-passe atual', cur), field('Nova palavra-passe (mínimo 8 caracteres)', nxt), pm, h('button', { class: 'btn sm', type: 'submit', style: 'justify-self:start' }, 'Guardar')),
    Questions(),
    form(async () => {
      if (!confirm('Apagar a conta, o histórico e os ficheiros? Não dá para desfazer.')) return;
      try { await api('/api/auth/me', { method: 'DELETE', body: { password: dpw.value } }); setToken(''); sessionEnded(); location.hash = '#/'; toast('Conta eliminada.'); }
      catch (e) { say(dm, false, e.message); }
    }, h('h3', {}, 'Eliminar conta'), h('p', { class: 'mut small' }, 'Apaga a conta, o histórico e os ficheiros no servidor.'), field('Palavra-passe', dpw), dm,
      h('button', { class: 'btn danger sm', type: 'submit', style: 'justify-self:start' }, icon('trash-2'), 'Eliminar conta')));
}
