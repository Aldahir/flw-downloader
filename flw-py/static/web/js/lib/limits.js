import { api } from './api.js';
import { store, emit } from './store.js';

// Plano atual e o que resta do dia (GET /api/billing), refeito ao entrar e depois de cada download.
export async function loadLimits() {
  try { store.limits = store.user ? await api('/api/billing') : null; } catch { store.limits = null; }
  if (store.limits) store.plans = store.limits.plans;
  emit('limits');
  return store.limits;
}
export const isPro = () => !!store.limits && store.limits.current.plan !== 'free';
