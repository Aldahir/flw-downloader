// Mantém store.jobs igual ao servidor: a lista vem de /api/v1/videos e o progresso de /api/progress/<id>.
import { api } from './api.js';
import { store, emit, platformOf } from './store.js';
import { isActive } from './format.js';

const STATE = { downloading: 'running', processing: 'running' };
function fromServer(s, old) {
  const url = s.url || old?.url || '';
  const status = STATE[s.status] || s.status;
  return {
    ...old, id: s.id, url, status,
    title: s.title || old?.title || '',
    progress: s.percent || 0,
    stage: s.status === 'processing' ? 'A converter' : 'A descarregar',
    speed: s.speed || '', eta: s.eta || '',
    files: s.files || [], error: status === 'error' ? s.error : '',
    mode: s.mode || old?.mode || 'video',
    createdAt: s.created_at ? Date.parse(s.created_at) : old?.createdAt || Date.now(),
    platform: platformOf(url), kind: url ? 'download' : 'import',
  };
}

let timer = 0;
function schedule() {
  clearTimeout(timer);
  if ([...store.jobs.values()].some(isActive)) timer = setTimeout(tick, 1500);
}
async function tick() {
  await Promise.all([...store.jobs.values()].filter(isActive).map(async (j) => {
    try {
      const d = fromServer(await api(`/api/progress/${j.id}`), j);
      if (!store.jobs.has(j.id)) return;
      store.jobs.set(j.id, d); emit(`job:${j.id}`);
      if (!isActive(d)) emit('finished');
    } catch (e) {
      if (e.status === 404) { store.jobs.delete(j.id); emit(`job:${j.id}`); }
    }
  }));
  emit('jobs'); schedule();
}

export async function refreshJobs() {
  if (!store.user) return resetJobs();
  const { videos } = await api('/api/v1/videos');
  const next = new Map(videos.map((v) => [v.id, fromServer(v, store.jobs.get(v.id))]));
  store.jobs.clear(); next.forEach((j, id) => store.jobs.set(id, j));
  emit('jobs'); schedule();
}
export function addJob(id, info) {
  store.jobs.set(id, fromServer({ id, status: 'queued', ...info }, null));
  emit('jobs'); schedule();
}
export function resetJobs() { clearTimeout(timer); store.jobs.clear(); emit('jobs'); }
// Apaga (ou cancela, se ainda estiver em curso). Some logo; se o servidor recusar, volta.
export async function removeJob(id) {
  const prev = store.jobs.get(id); store.jobs.delete(id); emit('jobs'); emit(`job:${id}`);
  try { await api(`/api/videos/${id}`, { method: 'DELETE' }); }
  catch (e) { if (prev && e.status !== 404) { store.jobs.set(id, prev); emit('jobs'); throw e; } }
  emit('finished');
}
export async function convertToMp3(jobId) {
  const { job_id: id } = await api('/api/convert/mp3', { body: { job_id: jobId } });
  addJob(id, { title: store.jobs.get(jobId)?.title, mode: 'audio' });
  return id;
}
