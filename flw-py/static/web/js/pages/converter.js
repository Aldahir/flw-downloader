import { h, icon, fill } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { store } from '../lib/store.js';
import { addJob } from '../lib/jobs-sync.js';
import { openAuth } from '../components/auth-dialog.js';
import { DownloadList } from '../components/download-list.js';
import { openJob, askDelete } from '../components/job-dialog.js';
import { jobList } from '../lib/store.js';

// Envia um ficheiro de áudio ou vídeo e devolve o MP3 (POST /api/convert/mp3, como na app).
export function ConverterPanel(ctx) {
  const msg = h('p', { class: 'msg', role: 'status', hidden: true });
  const input = h('input', { type: 'file', accept: 'video/*,audio/*', hidden: true });
  const pick = h('button', { class: 'btn', onclick: () => (store.user ? input.click() : openAuth()) }, icon('upload'), 'Escolher ficheiro…');
  const list = DownloadList({ empty: [h('strong', {}, 'Ainda não converteste nada')], onOpen: openJob, onDelete: askDelete });
  const draw = () => list.set(jobList().filter((j) => j.kind === 'import'));
  input.onchange = async () => {
    const f = input.files[0]; input.value = ''; if (!f) return;
    pick.disabled = true; msg.className = 'msg'; msg.textContent = `A enviar ${f.name}…`; msg.hidden = false;
    try {
      const form = new FormData(); form.append('file', f);
      const { job_id: id } = await api('/api/convert/mp3', { body: form });
      addJob(id, { title: f.name.replace(/\.[^.]+$/, ''), mode: 'audio' }); msg.hidden = true;
    } catch (e) { msg.className = 'msg bad'; msg.textContent = e.message; }
    pick.disabled = false;
  };
  ctx.on('jobs', draw); ctx.cleanup(() => list.destroy()); draw();
  return h('div', { class: 'panel' }, h('h2', {}, 'Converter para MP3'), h('p', {}, 'Escolhe um vídeo ou áudio (até 1 GB). O ficheiro é enviado ao servidor, convertido e fica disponível para guardares.'),
    h('div', { class: 'row' }, pick, input), msg, list.el);
}
