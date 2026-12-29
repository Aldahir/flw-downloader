import { h, fill, brand, icon } from '../lib/dom.js';
import { platformLabel } from '../lib/store.js';
import { STATUS, isActive } from '../lib/format.js';
import { fileUrl } from '../lib/api.js';

// Uma linha da lista. Devolve { el, update(job) } para o progresso não reconstruir a lista.
export function DownloadItem(job, { onOpen, onDelete }) {
  const thumb = h('div', { class: 'thumb' });
  const title = h('h3'); const sub = h('div', { class: 'sub-line' });
  const prog = h('div', { class: 'prog' }); const err = h('div', { class: 'err', role: 'alert' });
  const acts = h('div', { class: 'acts' });
  const el = h('article', { class: 'dl' }, thumb, h('div', {}, title, sub, prog, err), acts);

  function update(j) {
    const pid = j.platform || 'other';
    fill(thumb, j.kind === 'import' || pid === 'other' ? icon(j.kind === 'import' ? 'file-play' : 'film') : brand(pid, ''));
    title.textContent = j.title || j.url || 'Download';
    sub.textContent = [j.kind === 'import' ? 'Conversão para MP3' : platformLabel(pid), j.mode === 'audio' ? 'Áudio' : 'Vídeo'].join(' · ');
    const active = isActive(j);
    if (active) {
      const known = j.status === 'running' && j.progress > 0;
      fill(prog,
        h('div', { class: 'prog-meta' }, h('span', {}, j.status === 'queued' ? 'Na fila' : `${j.stage} · ${Math.round(j.progress)}%`),
          h('span', {}, [j.speed, j.eta && `falta ${j.eta}`].filter(Boolean).join(' · '))),
        h('div', { class: `bar${known || j.status === 'queued' ? '' : ' indeterminate'}`, role: 'progressbar', 'aria-valuemin': 0, 'aria-valuemax': 100, 'aria-valuenow': Math.round(j.progress), 'aria-label': 'Progresso' }, h('i', { style: `width:${j.status === 'queued' ? 0 : j.progress}%` })));
    } else fill(prog, h('span', { class: `pill ${j.status === 'done' ? 'ok' : j.status === 'error' ? 'bad' : ''}` }, STATUS[j.status] || j.status));
    err.textContent = j.error || ''; err.hidden = !j.error;
    fill(acts,
      j.status === 'done' ? h('a', { class: 'btn sm', href: fileUrl(j.id), download: '' }, icon('download'), 'Guardar') : null,
      active ? h('button', { class: 'btn soft sm', onclick: () => onDelete(j.id, j) }, 'Cancelar') : h('button', { class: 'btn soft sm', onclick: () => onOpen(j.id) }, 'Detalhes'),
      active ? null : h('button', { class: 'icon-btn', 'aria-label': 'Apagar', title: 'Apagar', onclick: () => onDelete(j.id, j) }, icon('trash-2')));
  }
  update(job);
  return { el, update };
}
