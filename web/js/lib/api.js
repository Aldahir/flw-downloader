// JSON calls to this server. Identical GETs that are already on their way share one request (no duplicate
// calls when two parts of the page ask for the same thing at once). `withHeaders: true` also returns headers.
const inflight = new Map();

export async function api(path, opts = {}) {
  let init = opts;
  if (opts.body != null && !(opts.body instanceof Blob)) {
    const body = typeof opts.body === 'string' ? opts.body : JSON.stringify(opts.body);
    init = { ...opts, method: opts.method || 'POST', headers: { 'Content-Type': 'application/json', ...opts.headers }, body };
  }
  const isGet = !init.method || init.method === 'GET';
  if (isGet && !opts.withHeaders && inflight.has(path)) return inflight.get(path);
  const p = (async () => {
    const r = await fetch(path, init); // same-origin: the session cookie travels with it
    const j = await r.json().catch(() => ({}));
    if (!r.ok) throw Object.assign(new Error(j.error || r.statusText), { detail: j.detail, status: r.status, upgrade: !!j.upgrade, activate: !!j.activate });
    return opts.withHeaders ? { data: j, headers: r.headers } : j;
  })();
  if (isGet && !opts.withHeaders) { inflight.set(path, p); p.finally(() => inflight.delete(path)).catch(() => {}); }
  return p;
}

// Data the server put in the page (session, plan, jobs) so the first screen needs no extra requests.
let boot;
export function bootData() {
  if (boot !== undefined) return boot;
  try { boot = JSON.parse(document.getElementById('boot')?.textContent || 'null'); } catch { boot = null; }
  return boot;
}
export const consumeBoot = () => { const b = bootData(); boot = null; return b; };
