import { h, fill } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { store, emit } from '../lib/store.js';
import { applyThemePref } from '../lib/theme.js';
import { toast } from '../lib/toast.js';

export function SettingsTab() {
  const s = { ...store.settings }; const root = h('div', { class: 'panel' });
  const seg = (key, opts) => h('div', { class: 'seg', role: 'radiogroup' }, opts.map(([v, l]) => h('button', { type: 'button', role: 'radio', 'aria-checked': String(s[key] === v), onclick: (e) => { s[key] = v; e.currentTarget.parentElement.querySelectorAll('button').forEach((b) => b.setAttribute('aria-checked', String(b === e.currentTarget))); } }, l)));
  const hgt = h('select', { class: 'input', style: 'width:auto', onchange: (e) => { s.defaultHeight = e.target.value ? Number(e.target.value) : null; } }, [['', 'Melhor disponível'], [2160, '2160p (4K)'], [1440, '1440p'], [1080, '1080p'], [720, '720p'], [480, '480p'], [360, '360p']].map(([v, l]) => h('option', { value: v, selected: String(s.defaultHeight ?? '') === String(v) }, l)));
  let [bm, bd] = (s.birthday || '-').split('-'); const setB = () => { s.birthday = bm && bd ? `${bm}-${bd}` : ''; };
  const two = (n) => String(n).padStart(2, '0'); const pickB = (label, opts, cur, set) => h('select', { class: 'input', style: 'width:auto', 'aria-label': label, onchange: (e) => { set(e.target.value); setB(); } }, h('option', { value: '' }, label), opts.map(([v, l]) => h('option', { value: v, selected: v === cur }, l)));
  const bDay = pickB('Dia', Array.from({ length: 31 }, (_, i) => [two(i + 1), i + 1]), bd, (v) => { bd = v; });
  const bMonth = pickB('Mês', ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'].map((l, i) => [two(i + 1), l]), bm, (v) => { bm = v; });
  const news = h('input', { type: 'checkbox', disabled: true });
  api('/api/me/newsletter').then((r) => { news.checked = r.subscribed; news.disabled = false; }).catch(() => {});
  news.onchange = async () => { const want = news.checked; news.disabled = true; try { const r = await api('/api/me/newsletter', { method: 'PUT', body: { subscribed: want } }); news.checked = r.subscribed; toast(r.subscribed ? 'Subscreveste a newsletter.' : 'Cancelaste a newsletter.'); } catch (e) { news.checked = !want; toast(e.message, 'bad'); } news.disabled = false; };
  return fill(root, h('h2', {}, 'Definições'),
    h('form', { class: 'card sheet', style: 'gap:18px', onsubmit: async (e) => { e.preventDefault(); try { store.settings = await api('/api/me/settings', { method: 'PUT', body: s }); applyThemePref(store.settings.theme); emit('user'); toast('Definições guardadas.'); } catch (er) { toast(er.message, 'bad'); } } },
      h('div', { class: 'field' }, h('span', {}, 'Tema'), seg('theme', [['auto', 'Como o sistema'], ['light', 'Claro'], ['dark', 'Escuro']])),
      h('div', { class: 'field' }, h('span', {}, 'Formato por omissão nos downloads'), seg('defaultKind', [['video', 'Vídeo (MP4)'], ['audio', 'Só áudio (MP3)']])),
      h('label', { class: 'field' }, h('span', {}, 'Qualidade máxima por omissão'), hgt),
      h('label', { class: 'chk' }, h('input', { type: 'checkbox', checked: s.scanReports !== false, onchange: (e) => { s.scanReports = e.target.checked; } }), 'Registar as leituras dos meus códigos QR dinâmicos (aparelho e local aproximado)'),
      h('label', { class: 'chk' }, h('input', { type: 'checkbox', checked: s.notifyStorage !== false, onchange: (e) => { s.notifyStorage = e.target.checked; } }), 'Avisar-me por email quando o armazenamento chegar a 75% e quando ficar cheio'),
      h('h3', { style: 'margin:6px 0 0' }, 'Felicitações por email'),
      h('label', { class: 'chk' }, h('input', { type: 'checkbox', checked: !!s.greetings, onchange: (e) => { s.greetings = e.target.checked; } }), 'Receber votos de Natal e Ano Novo'),
      h('div', { class: 'field' }, h('span', {}, 'Aniversário (opcional, só dia e mês)'), h('div', { class: 'row' }, bDay, bMonth)),
      h('button', { class: 'btn sm', type: 'submit', style: 'justify-self:start' }, 'Guardar definições')),
    h('div', { class: 'card sheet', style: 'gap:10px;margin-top:18px' }, h('h3', {}, 'Newsletter'), h('label', { class: 'chk' }, news, `Receber novidades em ${store.user?.email || 'no meu email'}`), h('p', { class: 'mut small' }, 'Guarda-se logo. Também podes cancelar no link que vem em cada newsletter.')));
}
