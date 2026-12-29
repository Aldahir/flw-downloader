import { h, icon } from '../lib/dom.js';

// Leitor: abre um ficheiro do computador ou um link direto (MP4/WebM) no leitor do navegador. Nada é enviado.
export function PlayerPanel(ctx) {
  const video = h('video', { controls: true, playsinline: true, hidden: true, style: 'width:100%;max-height:70vh;background:#000;border-radius:12px' });
  const msg = h('p', { class: 'msg bad', role: 'alert', hidden: true });
  const input = h('input', { type: 'file', accept: 'video/*,audio/*', hidden: true });
  const link = h('input', { class: 'input', type: 'url', placeholder: 'Link direto de um vídeo (MP4, WebM)', 'aria-label': 'Link de um vídeo', style: 'flex:1 1 220px' });
  let url = '';
  const free = () => { if (url) URL.revokeObjectURL(url); url = ''; };
  const open = (src) => { msg.hidden = true; video.hidden = false; video.src = src; video.play().catch(() => {}); };
  input.onchange = () => { const f = input.files[0]; if (!f) return; free(); url = URL.createObjectURL(f); open(url); };
  video.onerror = () => { video.hidden = true; msg.textContent = 'O navegador não consegue reproduzir este formato ou link.'; msg.hidden = false; };
  ctx.cleanup(() => { video.pause(); free(); });
  return h('div', { class: 'panel' }, h('h2', {}, 'Leitor de vídeo'), h('p', {}, 'Abre um ficheiro teu ou um link direto. O ficheiro não sai do teu computador.'),
    h('div', { class: 'row' }, h('button', { class: 'btn', onclick: () => input.click() }, icon('folder-open'), 'Abrir ficheiro…'), input),
    h('form', { class: 'row', onsubmit: (e) => { e.preventDefault(); if (link.value.trim()) { free(); open(link.value.trim()); } } }, link, h('button', { class: 'btn soft', type: 'submit' }, icon('play'), 'Reproduzir')),
    msg, video);
}
