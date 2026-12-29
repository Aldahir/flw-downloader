// Estado partilhado, com temas. As páginas subscrevem com ctx.on(), limpo a cada mudança de rota.
const subs = new Map();
export const store = { user: null, avatar: '', jobs: new Map(), limits: null, site: {}, plans: [] };
export const on = (topic, fn) => { const s = subs.get(topic) || new Set(); s.add(fn); subs.set(topic, s); return () => s.delete(fn); };
export const emit = (topic) => (subs.get(topic) || []).forEach((fn) => fn());
export const PLATFORMS = [
  { id: 'youtube', label: 'YouTube', hosts: ['youtube.com', 'youtu.be'] },
  { id: 'instagram', label: 'Instagram', hosts: ['instagram.com'] },
  { id: 'tiktok', label: 'TikTok', hosts: ['tiktok.com'] },
  { id: 'facebook', label: 'Facebook', hosts: ['facebook.com', 'fb.watch'] },
  { id: 'twitter', label: 'X (Twitter)', hosts: ['twitter.com', 'x.com'] },
  { id: 'vimeo', label: 'Vimeo', hosts: ['vimeo.com'] },
  { id: 'twitch', label: 'Twitch', hosts: ['twitch.tv'] },
  { id: 'reddit', label: 'Reddit', hosts: ['reddit.com', 'redd.it'] },
];
store.platforms = PLATFORMS;
export function platformOf(url) {
  let host = '';
  try { host = new URL(url).hostname.toLowerCase(); } catch { return 'other'; }
  return PLATFORMS.find((p) => p.hosts.some((h) => host === h || host.endsWith(`.${h}`)))?.id || 'other';
}
export const platformLabel = (id) => PLATFORMS.find((p) => p.id === id)?.label || 'Outras fontes';
export const jobList = () => [...store.jobs.values()].sort((a, b) => b.createdAt - a.createdAt);
export const countByPlatform = (list = jobList()) => { const m = new Map(); for (const j of list) m.set(j.platform || 'other', (m.get(j.platform || 'other') || 0) + 1); return m; };

// Preferências guardadas neste navegador (no telemóvel também ficam no aparelho).
const PREFS = 'flw-prefs';
export const prefs = () => { try { return JSON.parse(localStorage.getItem(PREFS)) || {}; } catch { return {}; } };
export const savePrefs = (p) => { try { localStorage.setItem(PREFS, JSON.stringify(p)); } catch { /* sem armazenamento */ } };
