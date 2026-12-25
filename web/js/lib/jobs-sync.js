// Keeps store.jobs in step with the server: one list fetch, then a live stream per active job.
import { api } from './api.js';
import { store, emit } from './store.js';
import { isActive } from './format.js';

const streams = new Map();
function watch(j) {
  if (!isActive(j) || streams.has(j.id)) return;
  const es = new EventSource(`/api/jobs/${j.id}/events`); streams.set(j.id, es);
  es.onmessage = (m) => {
    const d = JSON.parse(m.data); store.jobs.set(d.id, d);
    if (!isActive(d)) { es.close(); streams.delete(d.id); emit('health'); }
    emit('jobs'); emit(`job:${d.id}`);
  };
  es.onerror = () => { es.close(); streams.delete(j.id); };
}
export function put(j) { store.jobs.set(j.id, j); watch(j); }
const replace = (list, hasMore) => {
  list.forEach(put); const ids = new Set(list.map((j) => j.id));
  for (const id of [...store.jobs.keys()]) if (!ids.has(id)) store.jobs.delete(id);
  store.jobsHasMore = hasMore; emit('jobs');
};
// `initial` = jobs already embedded in the page by the server (no request needed).
export async function refreshJobs(initial = null) {
  if (initial) return replace(initial, initial.length >= 500);
  const { data, headers } = await api('/api/jobs', { withHeaders: true });
  return replace(data, headers.get('X-Has-More') === '1');
}
// Older jobs, one page at a time (the first page is the newest 500).
export async function loadOlderJobs() {
  const oldest = Math.min(...[...store.jobs.values()].map((j) => j.createdAt));
  const { data, headers } = await api(`/api/jobs?before=${oldest}`, { withHeaders: true });
  data.forEach(put); store.jobsHasMore = headers.get('X-Has-More') === '1'; emit('jobs');
}
// Without an account, a saved file is deleted from the server: refresh the list once that happens.
export function watchSaved() { let n = 0; const t = setInterval(() => { n++; refreshJobs().catch(() => {}); if (n >= 10) clearInterval(t); }, 12_000); }
export function resetJobs() { streams.forEach((es) => es.close()); streams.clear(); store.jobs.clear(); emit('jobs'); }
// Optimistic: the job disappears at once; if the server refuses, it comes back with an error.
export async function removeJob(id) {
  const prev = store.jobs.get(id); store.jobs.delete(id); emit('jobs');
  try { await api(`/api/jobs/${id}`, { method: 'DELETE' }); }
  catch (e) { if (prev) store.jobs.set(id, prev); emit('jobs'); throw e; }
}
