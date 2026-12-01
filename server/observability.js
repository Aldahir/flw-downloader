// Request timing: every response gets a Server-Timing header (visible in the browser's network panel), and
// requests slower than SLOW_REQUEST_MS (default 1000) are logged and kept in a short list for admins
// (GET /api/admin/slow). Long-lived streams (SSE, file downloads) are not measured.
// For a full tracing backend, OpenTelemetry can be added later; this keeps the app dependency-free.
const SLOW_MS = Number(process.env.SLOW_REQUEST_MS) || 1000;
const recent = []; // newest first, max 100
const SKIP = /^\/(files|uploads|vendor)\/|\/events$/;

export function timing() {
  return (req, res, next) => {
    if (SKIP.test(req.path)) return next();
    const t0 = process.hrtime.bigint();
    const ms = () => Number(process.hrtime.bigint() - t0) / 1e6;
    const writeHead = res.writeHead;
    res.writeHead = function patched(...args) { try { if (!res.headersSent) res.setHeader('Server-Timing', `app;dur=${ms().toFixed(1)}`); } catch { /* ignore */ } return writeHead.apply(this, args); };
    res.on('finish', () => {
      const d = ms(); if (d < SLOW_MS) return;
      const entry = { at: Date.now(), method: req.method, path: req.path, status: res.statusCode, ms: Math.round(d) };
      recent.unshift(entry); if (recent.length > 100) recent.pop();
      console.warn(`Pedido lento: ${entry.method} ${entry.path} ${entry.status} ${entry.ms} ms`);
    });
    next();
  };
}
export const slowRequests = () => recent.slice();
