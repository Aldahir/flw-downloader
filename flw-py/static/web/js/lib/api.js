// Pedidos à API Flask: as mesmas rotas e o mesmo Bearer JWT da app do telemóvel.
const KEY = 'flw-token';
const safe = (fn) => { try { return fn(); } catch { return null; } };
let token = safe(() => localStorage.getItem(KEY)) || '';
let onExpired = () => {};
export const getToken = () => token;
export function setToken(t) { token = t || ''; safe(() => (token ? localStorage.setItem(KEY, token) : localStorage.removeItem(KEY))); }
export const whenExpired = (fn) => { onExpired = fn; };

async function send(path, opts = {}) {
  const headers = { 'X-FLW-Platform': 'web', ...opts.headers };
  const sent = token;
  if (sent) headers.Authorization = `Bearer ${sent}`;
  let { body, method } = opts;
  if (body != null) {
    method ||= 'POST';
    if (!(body instanceof FormData)) { headers['Content-Type'] = 'application/json'; body = JSON.stringify(body); }
  }
  const r = await fetch(path, { method, headers, body });
  if (!r.ok) {
    const j = await r.json().catch(() => ({}));
    // Só termina a sessão quando o servidor recusa a chave que foi mesmo enviada.
    if (r.status === 401 && sent && sent === token && path !== '/api/auth/login') { setToken(''); onExpired(); }
    throw Object.assign(new Error(j.error || r.statusText), { status: r.status, code: j.code });
  }
  return r;
}
export const api = async (path, opts) => (await send(path, opts)).json();
export const apiBlob = async (path, opts) => (await send(path, opts)).blob();
// O navegador não envia cabeçalhos numa ligação: o ficheiro leva a chave no endereço, como a API prevê.
export const fileUrl = (jobId) => `/api/file/${jobId}?token=${encodeURIComponent(token)}`;
