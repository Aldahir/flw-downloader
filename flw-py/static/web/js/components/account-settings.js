import { h } from '../lib/dom.js';
import { prefs, savePrefs } from '../lib/store.js';
import { applyThemePref } from '../lib/theme.js';
import { toast } from '../lib/toast.js';

export function SettingsTab() {
  const s = { theme: 'auto', kind: 'video', height: 0, ...prefs() };
  const seg = (key, opts) => h('div', { class: 'seg', role: 'radiogroup' }, opts.map(([v, l]) => h('button', { type: 'button', role: 'radio', 'aria-checked': String(s[key] === v), onclick: (e) => { s[key] = v; e.currentTarget.parentElement.querySelectorAll('button').forEach((b) => b.setAttribute('aria-checked', String(b === e.currentTarget))); } }, l)));
  const height = h('select', { class: 'input', style: 'width:auto', onchange: (e) => { s.height = Number(e.target.value); } }, [[0, 'Melhor disponível'], [2160, '2160p (4K)'], [1440, '1440p'], [1080, '1080p'], [720, '720p'], [480, '480p'], [360, '360p']].map(([v, l]) => h('option', { value: v, selected: s.height === v }, l)));
  return h('div', { class: 'panel' }, h('h2', {}, 'Definições'),
    h('form', { class: 'card sheet', style: 'gap:18px', onsubmit: (e) => { e.preventDefault(); savePrefs(s); applyThemePref(s.theme); toast('Definições guardadas neste navegador.'); } },
      h('div', { class: 'field' }, h('span', {}, 'Tema'), seg('theme', [['auto', 'Como o sistema'], ['light', 'Claro'], ['dark', 'Escuro']])),
      h('div', { class: 'field' }, h('span', {}, 'Formato por omissão nos downloads'), seg('kind', [['video', 'Vídeo'], ['audio', 'Só áudio']])),
      h('label', { class: 'field' }, h('span', {}, 'Qualidade máxima por omissão'), height),
      h('button', { class: 'btn sm', type: 'submit', style: 'justify-self:start' }, 'Guardar definições')));
}
