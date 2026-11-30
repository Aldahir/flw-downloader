import test, { after } from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import { cache } from '../server/cache.js';
import { companyInfo } from '../server/legal.js';
import { run, TimeoutError } from '../server/run.js';
import { securityHeaders } from '../server/security.js';
import { timing, slowRequests } from '../server/observability.js';
import { sweepPersonalData } from '../server/retention.js';
import { createQrDynamic } from '../server/qr-dynamic.js';
import { createAuth } from '../server/auth.js';
import { testPool as pool, skip, clean } from './db-helper.js';

after(() => pool.end());

test('cache: read-through, expiry and invalidation', async () => {
  cache.clear(); let calls = 0;
  const f = () => { calls++; return { n: calls }; };
  assert.deepEqual(await cache.wrap('k', 30, f), { n: 1 });
  assert.deepEqual(await cache.wrap('k', 30, f), { n: 1 }); // cached
  await cache.del('k');
  assert.deepEqual(await cache.wrap('k', 30, f), { n: 2 });
  await cache.set('short', 1, -1); assert.equal(await cache.get('short'), undefined); // already expired
});

test('company details only come from the environment, nothing invented', () => {
  assert.deepEqual(companyInfo({}), { name: '', nif: '', address: '', email: '', phone: '', complete: false });
  const c = companyInfo({ COMPANY_NAME: 'X, Lda', COMPANY_NIF: '5000000000', COMPANY_ADDRESS: 'Luanda', COMPANY_EMAIL: 'a@b.ao' });
  assert.equal(c.complete, true); assert.equal(c.name, 'X, Lda');
});

test('run() stops a process that takes longer than timeoutMs', async () => {
  await assert.rejects(run(process.execPath, ['-e', 'setTimeout(() => {}, 5000)'], { timeoutMs: 300 }), TimeoutError);
  assert.equal((await run(process.execPath, ['-e', 'process.stdout.write("ok")'], { timeoutMs: 5000 })), 'ok');
});

async function serve(app) {
  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  return { url: `http://127.0.0.1:${srv.address().port}`, close: () => new Promise((r) => srv.close(r)) };
}

test('security headers and Server-Timing are on every response; slow requests are recorded', async () => {
  process.env.SLOW_REQUEST_MS = '1000';
  const app = express(); app.use(securityHeaders()); app.use(timing());
  app.get('/ok', (_q, r) => r.json({ ok: true }));
  app.get('/slow', (_q, r) => setTimeout(() => r.json({ ok: true }), 1100));
  const s = await serve(app);
  try {
    const r = await fetch(`${s.url}/ok`);
    assert.match(r.headers.get('content-security-policy'), /default-src 'self'/);
    assert.match(r.headers.get('content-security-policy'), /frame-ancestors 'none'/);
    assert.equal(r.headers.get('x-content-type-options'), 'nosniff');
    assert.equal(r.headers.get('x-frame-options'), 'DENY');
    assert.match(r.headers.get('server-timing'), /^app;dur=\d/);
    await fetch(`${s.url}/slow`);
    assert.ok(slowRequests().some((x) => x.path === '/slow' && x.ms >= 1000));
  } finally { await s.close(); }
});

test('retention: old personal data is removed, recent data is kept', { skip }, async () => {
  await clean();
  const auth = createAuth(pool); const { user } = await auth.register({ name: 'R', email: 'r@example.com', password: 'password 123' });
  await pool.query("INSERT INTO login_events (user_id, email, ok, at) VALUES (?, 'r@example.com', 1, NOW(3) - INTERVAL 400 DAY), (?, 'r@example.com', 1, NOW(3))", [user.id, user.id]);
  await pool.query("INSERT INTO mail_log (to_email, template, subject, created_at) VALUES ('r@example.com', 't', 's', NOW(3) - INTERVAL 400 DAY), ('r@example.com', 't', 's', NOW(3))");
  await pool.query("INSERT INTO download_usage (subject, day, downloads) VALUES ('u:x', CURRENT_DATE - INTERVAL 40 DAY, 1), ('u:x', CURRENT_DATE, 1)");
  const r = await sweepPersonalData(pool);
  assert.equal(r.loginEvents, 1); assert.equal(r.mailLog, 1); assert.equal(r.downloadUsage, 1);
  const [[{ n }]] = await pool.query('SELECT COUNT(*) n FROM login_events WHERE user_id=?', [user.id]);
  assert.equal(n, 2); // the recent one + the one from register()
});

test('QR list counts scans with one aggregate query (no N+1)', { skip }, async () => {
  await clean();
  const auth = createAuth(pool); const { user } = await auth.register({ name: 'Q', email: 'q@example.com', password: 'password 123' });
  const qrs = createQrDynamic(pool);
  const a = await qrs.create(user.id, { title: 'A', target: 'https://a.example' });
  await qrs.create(user.id, { title: 'B', target: 'https://b.example' });
  await pool.query('INSERT INTO qr_scans (qr_id) VALUES (?), (?)', [a.id, a.id]);
  const list = await qrs.list(user.id);
  assert.deepEqual(list.map((q) => [q.title, q.scans]).sort(), [['A', 2], ['B', 0]]);
});
