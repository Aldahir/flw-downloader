import { api } from './api.js';
import { store, emit } from './store.js';
import { openAuth } from '../components/auth-dialog.js';

// The current plan and what is left of today's free allowance (GET /api/limits). Refreshed at start-up,
// when the account changes and after each download.
export async function loadLimits() {
  try { store.limits = await api('/api/limits'); } catch { store.limits = null; }
  emit('limits');
  return store.limits;
}
export const isPro = () => !!store.limits?.pro;

// Runs `fn` only for a Pro account: otherwise asks to sign in, or sends to the pricing page.
export function proOnly(fn) {
  return (...args) => {
    if (!store.user) return openAuth('login', () => (isPro() ? fn(...args) : (location.hash = '#/precos')));
    if (!isPro()) { location.hash = '#/precos'; return undefined; }
    return fn(...args);
  };
}
