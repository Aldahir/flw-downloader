import test, { after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { createRequire } from 'node:module';
import { createAuth } from '../server/auth.js';
import { createMailer } from '../server/mailer.js';
import { createPayments } from '../server/payments.js';
import { createKeys } from '../server/api-keys.js';
import { createNewsletter } from '../server/newsletter.js';
import { createAccountRequests } from '../server/account-requests.js';
import { createLoginLock } from '../server/login-lock.js';
import { TEMPLATES, SAMPLE, renderEmail } from '../server/email-templates.js';
import { sweepWebLogs } from '../server/web-logs.js';
import { testPool as pool, skip, clean } from './db-helper.js';

const JSZip = createRequire(import.meta.url)('jszip');
// A tiny SMTP server that keeps what it receives. `refuse` makes it reject messages.
process.env.ADMIN_EMAILS = 'team@example.com'; // not the real one from .env
const smtp = { box: [], refuse: false };
const server = net.createServer((s) => {
  let data = null, buf = ''; s.write('220 test\r\n'); s.on('error', () => {});
  s.on('data', (d) => { buf += d; let i;
    while ((i = buf.indexOf('\r\n')) >= 0) { const l = buf.slice(0, i); buf = buf.slice(i + 2);
      if (data !== null) { if (l === '.') { smtp.box.push(data); data = null; s.write('250 ok\r\n'); } else data += `${l}\n`; }
      else if (/^DATA/i.test(l)) { if (smtp.refuse) s.write('451 later\r\n'); else { data = ''; s.write('354 go\r\n'); } }
      else if (/^QUIT/i.test(l)) { s.write('221 bye\r\n'); s.end(); } else s.write('250 ok\r\n'); } });
});
await new Promise((r) => { server.listen(0, '127.0.0.1', r); });
const smtpUrl = `smtp://127.0.0.1:${server.address().port}?ignoreTLS=true`;
const uploads = fs.mkdtempSync(path.join(os.tmpdir(), 'flw-life-'));
const ana = { name: 'Ana', email: 'ana@example.com', password: 'password 123' };
let mailer, auth, payments, requests, removed, clock;
beforeEach(async () => {
  if (skip) return; await clean(); smtp.box = []; smtp.refuse = false; removed = []; clock = Date.now();
  mailer = createMailer(pool, { smtpUrl }); auth = createAuth(pool, { now: () => clock, notify: (e, u, d) => removed.push([e, u.email, d.wait]) });
  payments = createPayments(pool, path.join(uploads, 'payment-proofs'));
  requests = createAccountRequests(pool, { auth, mailer, avatars: { remove: () => removed.push('avatar') }, removeOwned: (id) => removed.push(`files:${id}`), uploads });
});
after(async () => { server.close(); await pool.end(); });
const count = async (t, w = '1=1', a = []) => (await pool.query(`SELECT COUNT(*) n FROM ${t} WHERE ${w}`, a))[0][0].n;

test('every email template renders, escapes what it is given and has a text version', () => {
  for (const n of Object.keys(TEMPLATES)) {
    const m = renderEmail(n, SAMPLE); assert.ok(m.subject && m.text.length > 30 && m.html.includes('FLW Downloader'), n);
    assert.doesNotMatch(m.html + m.text + m.subject, /undefined|\[object|NaN|Invalid Date/, n);
    const evil = Object.fromEntries(Object.entries(SAMPLE).map(([k, v]) => [k, typeof v === 'string' ? '<img src=x>"\r\nBcc: x' : v]));
    const e = renderEmail(n, evil); assert.ok(!e.html.includes('<img'), n); assert.doesNotMatch(e.subject, /[\r\n]/, n);
  }
  assert.throws(() => renderEmail('constructor', {}));
});

test('a failed email is retried, then recorded as sent without its data', { skip }, async () => {
  smtp.refuse = true; assert.equal((await mailer.send(ana.email, 'welcome', { name: 'Ana' })).sent, false);
  smtp.refuse = false; assert.equal(await mailer.flush(), 1); assert.equal(await mailer.flush(), 0); assert.equal(smtp.box.length, 1);
  const [[r]] = await pool.query('SELECT sent, retry, data FROM mail_log'); assert.deepEqual([r.sent, r.retry, r.data], [1, 0, null]);
});

test('login lock: 8 wrong attempts, then 15 min, 30 min, 1 h, 1 day, 1 day', { skip }, async () => {
  await auth.register(ana); const bad = () => auth.login({ email: ana.email, password: 'wrong wrong' });
  for (let i = 0; i < 7; i++) await assert.rejects(bad(), (e) => e.status === 401);
  for (const [wait, min] of [['15 minutos', 15], ['30 minutos', 30], ['1 hora', 60], ['1 dia', 1440], ['1 dia', 1440]]) {
    await assert.rejects(bad(), (e) => e.status === 429 && e.message.includes(wait));
    await assert.rejects(auth.login(ana), (e) => e.status === 429); // even the right password waits
    clock += min * 60_000 + 1000;
  }
  assert.ok((await auth.login(ana)).token); await assert.rejects(bad(), (e) => e.status === 401); // cleared
  assert.equal(removed.filter((r) => r[0] === 'login_locked').length, 5);
});
test('login lock: parallel guesses cannot exceed 8, unknown emails lock too and are not stored', { skip }, async () => {
  const r = await Promise.all(Array.from({ length: 25 }, () => createLoginLock(pool).attempt('x@example.com')));
  assert.equal(r.filter((x) => !x.locked).length, 8);
  for (let i = 0; i < 8; i++) await auth.login({ email: 'ghost@example.com', password: 'nope nope' }).catch(() => {});
  await assert.rejects(auth.login({ email: 'ghost@example.com', password: 'nope nope' }), (e) => e.status === 429);
  assert.equal(await count('login_events', "email LIKE '%ghost%'"), 0); assert.equal(await count('login_locks', "id LIKE '%@%'"), 0);
});
test('login lock: the right password on the 8th try works; a quiet day starts over', { skip }, async () => {
  await auth.register(ana); const bad = () => auth.login({ email: ana.email, password: 'wrong wrong' }).catch((e) => e);
  for (let i = 0; i < 7; i++) await bad(); assert.ok((await auth.login(ana)).token);
  for (let i = 0; i < 8; i++) await bad(); clock += 15 * 60_000 + 25 * 3_600_000; assert.equal((await bad()).status, 401);
});

test('deletion: deactivates, the team completes it, payments and proofs stay, personal data goes', { skip }, async () => {
  const { user, token } = await auth.register(ana); const other = (await auth.register({ ...ana, email: 'bo@example.com' })).user;
  const keys = createKeys(pool); const { key } = await keys.create(user.id, 'k'); assert.ok(await keys.verify(key));
  const p = await payments.create(user.id, { kind: 'plan', itemId: 'pro_base' }); await payments.proof(user.id, p.id, Buffer.from('proof'), 'image/png'); await payments.approve(p.id);
  const c = await payments.create(user.id, { kind: 'plan', itemId: 'pro_plus' }); await payments.cancel(user.id, c.id);
  await createNewsletter(pool, mailer).subscribe(ana.email, user.id);
  await pool.query("INSERT INTO jobs (id, user_id, kind, title, url, platform, status, created_at) VALUES ('j1', ?, 'download', 'Secret title', 'https://s.example', 'youtube', 'done', NOW(3))", [user.id]);
  await pool.query("INSERT INTO download_usage (subject, day, downloads) VALUES (?, CURRENT_DATE, 2)", [`u:${user.id}`]);

  await assert.rejects(requests.requestDeletion(user, 'wrong'), (e) => e.status === 401); assert.ok(await auth.userFromToken(token));
  const { id } = await requests.requestDeletion(user, ana.password);
  assert.equal(await auth.userFromToken(token), null); assert.equal(await keys.verify(key), null); assert.equal(await count('users'), 2); assert.equal(await count('jobs'), 1);
  await assert.rejects(auth.login(ana), (e) => e.status === 403); await assert.rejects(auth.login({ ...ana, password: 'x' }), (e) => e.status === 401);
  await assert.rejects(auth.register(ana), (e) => e.status === 409);
  assert.equal((await requests.pending())[0].payments, 2);

  const open = await payments.create(user.id, { kind: 'plan', itemId: 'pro_max' }); await assert.rejects(requests.complete(id), (e) => e.status === 409); await payments.reject(open.id, 'x');
  const [a, b] = await Promise.allSettled([requests.complete(id), requests.complete(id)]); assert.deepEqual([a.status, b.status].sort(), ['fulfilled', 'rejected']); // only once
  assert.match(smtp.box.at(-1), /Subject: A tua conta foi apagada/);
  assert.equal(await count('payment_requests'), 3); assert.equal(await count('payment_requests', 'user_id IS NULL AND former_account IS NOT NULL'), 3); assert.ok(fs.existsSync(path.join(uploads, 'payment-proofs', `${p.id}.png`)));
  for (const [t, w, v] of [['users', 'id=?', user.id], ['jobs', '1=1 OR id=?', ''], ['mail_log', 'to_email=?', ana.email], ['newsletter_subscribers', 'email=?', ana.email], ['login_events', 'email=?', ana.email], ['download_usage', 'subject=?', `u:${user.id}`], ['api_keys', 'user_id=?', user.id]]) assert.equal(await count(t, w, [v]), 0, t);
  const [[d]] = await pool.query('SELECT * FROM deleted_accounts'); const all = JSON.stringify(d);
  assert.equal(d.last_plan, 'pro_base'); assert.doesNotMatch(all, /ana@|Secret|s\.example/); assert.ok(!all.includes(user.id)); assert.match(all, /youtube/);
  assert.ok(removed.includes(`files:${user.id}`) && removed.includes('avatar')); assert.equal(await count('users', 'id=?', [other.id]), 1);
});
test('deletion: needs working email; an unsent confirmation is retried and then forgotten; can be reversed', { skip }, async () => {
  const { user } = await auth.register(ana); let { id } = await requests.requestDeletion(user, ana.password);
  await requests.reactivate(id); assert.ok((await auth.login(ana)).token); await assert.rejects(requests.complete(id), (e) => e.status === 404);
  ({ id } = await requests.requestDeletion(user, ana.password));
  const offline = createAccountRequests(pool, { auth, mailer: createMailer(pool, { smtpUrl: '' }), avatars: { remove() {} }, removeOwned() {}, uploads });
  await assert.rejects(offline.complete(id), (e) => e.status === 409); assert.equal(await count('users'), 1);
  smtp.refuse = true; assert.equal((await requests.complete(id)).sent, false); assert.equal(await count('mail_log', 'retry=1 AND to_email=?', [ana.email]), 1);
  smtp.refuse = false; await mailer.flush(); assert.equal(await count('mail_log', 'to_email=?', [ana.email]), 0); assert.ok(smtp.box.some((m) => /A tua conta foi apagada/.test(m)));
});

test('data request: acknowledged, collected into a ZIP, announced, private and once a day', { skip }, async () => {
  const { user } = await auth.register(ana); const other = (await auth.register({ ...ana, email: 'bo@example.com' })).user;
  const p = await payments.create(user.id, { kind: 'plan', itemId: 'pro_base' }); await payments.proof(user.id, p.id, Buffer.from('my proof'), 'image/png');
  const { id } = await requests.requestExport(user); await assert.rejects(requests.requestExport(user), (e) => e.status === 429);
  assert.equal((await requests.latestExport(user.id)).status, 'pending'); await requests.processExports(); assert.equal((await requests.latestExport(user.id)).status, 'done');
  assert.ok(smtp.box.some((m) => /Estamos a reunir os teus dados/.test(m)) && smtp.box.some((m) => /prontos/.test(m)));
  assert.equal(await requests.exportFile(other.id, id), null); assert.equal(await requests.exportFile(user.id, '../x'), null);
  const zip = await JSZip.loadAsync(fs.readFileSync(await requests.exportFile(user.id, id))); const d = JSON.parse(await zip.file('dados.json').async('string'));
  assert.equal(d.profile.email, ana.email); assert.equal(await zip.file(`comprovativos/${p.reference}.png`).async('string'), 'my proof');
  const [[h]] = await pool.query('SELECT hash, salt FROM users WHERE id=?', [user.id]); const raw = JSON.stringify(d); assert.ok(!raw.includes(h.hash) && !raw.includes(h.salt));
  await pool.query('UPDATE account_requests SET expires_at=NOW(3) - INTERVAL 1 DAY'); const f = path.join(uploads, 'exports', `${id}.zip`); assert.equal(await requests.exportFile(user.id, id), null); await requests.sweep(); assert.ok(!fs.existsSync(f));
});

test('newsletter: subscribe once, cancel by token or account', { skip }, async () => {
  const n = createNewsletter(pool, mailer); await n.subscribe(ana.email); await n.subscribe(ana.email); assert.equal(smtp.box.length, 1);
  const [[{ token }]] = await pool.query('SELECT token FROM newsletter_subscribers'); assert.match(smtp.box[0], /List-Unsubscribe:/);
  await n.cancelByToken('0'.repeat(32)); assert.equal(await n.isSubscribed(ana.email), true); await n.cancelByToken(token); assert.equal(await n.isSubscribed(ana.email), false); assert.equal(await n.validToken(token), false);
  await n.subscribe(ana.email); assert.equal(await n.isSubscribed(ana.email), true); await n.cancel(ana.email); assert.equal(await n.isSubscribed(ana.email), false);
});

test('web server logs: nothing older than 48 hours, other files untouched', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'flw-logs-')); const now = Date.now();
  const put = (f, hours) => { fs.writeFileSync(path.join(dir, f), 'x'); const t = (now - hours * 3_600_000) / 1000; fs.utimesSync(path.join(dir, f), t, t); };
  put('access-2026-11-27T10.log', 47); put('access-2026-11-30T10.log', 2); put('access.log', 60); put('error.log', 0); put('nginx.pid', 99); put('error-old.log', 60);
  assert.equal(sweepWebLogs(dir, now), 3); const left = fs.readdirSync(dir);
  assert.ok(left.includes('access-2026-11-30T10.log') && left.includes('nginx.pid') && !left.includes('access.log')); assert.equal(fs.statSync(path.join(dir, 'error.log')).size, 0); assert.equal(left.filter((f) => /^error-.+\.log$/.test(f)).length, 1);
  assert.equal(sweepWebLogs('', now), 0);
});
