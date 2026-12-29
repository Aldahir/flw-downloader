// Entrar e sair: guarda a chave, carrega o que é da conta e avisa a interface.
import { api, apiBlob, setToken, getToken, whenExpired } from './api.js';
import { store, emit } from './store.js';
import { refreshJobs, resetJobs } from './jobs-sync.js';
import { loadLimits } from './limits.js';

export async function loadAvatar() {
  if (store.avatar) URL.revokeObjectURL(store.avatar);
  store.avatar = '';
  try { store.avatar = URL.createObjectURL(await apiBlob('/api/auth/me/avatar')); } catch { /* sem foto */ }
  emit('user');
}
async function loadAccount() {
  emit('user');
  await Promise.all([refreshJobs(), loadLimits(), loadAvatar()]);
}
function forget() {
  store.user = null; store.limits = null;
  if (store.avatar) URL.revokeObjectURL(store.avatar);
  store.avatar = '';
  resetJobs(); emit('limits'); emit('user');
}
export async function signIn(r) { setToken(r.access_token); store.user = r.user; await loadAccount(); }
export async function signOut() { try { await api('/api/auth/logout', { body: {} }); } catch { /* sai na mesma */ } setToken(''); forget(); }
export { forget as sessionEnded };
export async function restore() {
  whenExpired(forget);
  if (!getToken()) return;
  try { store.user = (await api('/api/auth/me')).user; } catch { return; }
  await loadAccount();
}
