import test, { after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { createAuth } from '../server/auth.js';
import { createRecovery, RecoveryError } from '../server/password-recovery.js';
import { createMailer } from '../server/mailer.js';
import { createSms, normalizePhone } from '../server/sms.js';
import { testPool as pool, skip, clean } from './db-helper.js';

const ana = { name: 'Ana', email: 'ana@example.com', password: 'password 123' };
let auth, rec, out, clock, sms;
beforeEach(async () => { if (skip) return; await clean(); out = []; clock = Date.now(); sms = { configured: true, send: async (to, text) => { out.push(['sms', to, text]); } };
  auth = createAuth(pool); rec = createRecovery(pool, { auth, sms, now: () => clock, mailer: { configured: true, send: async (to, t, d) => { out.push([t, to, d.code]); } } }); });
after(() => pool.end());
const settle = async (n) => { for (let i = 0; i < 100 && out.length < n; i++) await new Promise((r) => setTimeout(r, 10)); };
const code = async () => { await rec.start({ email: ana.email }, 'ip'); await settle(1); return out.at(-1)[2]; };

test('email code, new password: sessions end, the lock lifts, everything works once', { skip }, async () => {
  const { token: old } = await auth.register(ana); for (let i = 0; i < 8; i++) await auth.login({ ...ana, password: 'x' }).catch(() => {});
  await assert.rejects(auth.login(ana), (e) => e.status === 429);
  const c = await code(); assert.match(c, /^\d{6}$/);
  const { token } = await rec.verify({ email: ' ANA@example.com ', code: `${c.slice(0, 3)} ${c.slice(3)}` }, 'ip');
  await assert.rejects(rec.verify({ email: ana.email, code: c }, 'ip'), RecoveryError); // the code is used up
  await assert.rejects(rec.reset({ token, password: 'short' }), RecoveryError); await assert.rejects(rec.reset({ token: 'x', password: 'brand new pass' }), RecoveryError);
  const r = await Promise.allSettled([1, 2, 3].map(() => rec.reset({ token, password: 'brand new pass' }))); assert.equal(r.filter((x) => x.status === 'fulfilled').length, 1);
  assert.equal(await auth.userFromToken(old), null); assert.ok((await auth.login({ ...ana, password: 'brand new pass' })).token); await assert.rejects(auth.login(ana)); assert.equal(out.at(-1)[0], 'password_changed');
  const [rows] = await pool.query('SELECT * FROM password_resets'); assert.equal(rows.length, 0);
});
test('5 guesses at most, even in parallel; codes expire; a new code replaces the old', { skip }, async () => {
  await auth.register(ana); let c = await code(); const bad = c === '000000' ? '111111' : '000000';
  const r = await Promise.allSettled(Array.from({ length: 20 }, (_, i) => rec.verify({ email: ana.email, code: i === 19 ? c : bad }, 'ip'))); assert.ok(r.slice(0, 19).every((x) => x.status === 'rejected'));
  const [[row]] = await pool.query('SELECT attempts FROM password_resets'); assert.ok(row.attempts <= 5); await assert.rejects(rec.verify({ email: ana.email, code: c }, 'ip'));
  clock += 61_000; const first = out.length; await rec.start({ email: ana.email }, 'ip'); await settle(first + 1); c = out.at(-1)[2]; clock += 10 * 60_000 + 1; await assert.rejects(rec.verify({ email: ana.email, code: c }, 'ip'));
  clock += 61_000; await rec.start({ email: ana.email }, 'ip'); await settle(first + 2); const d = out.at(-1)[2]; if (c !== d) await assert.rejects(rec.verify({ email: ana.email, code: c }, 'ip')); assert.ok((await rec.verify({ email: ana.email, code: d }, 'ip')).token);
});
test('unknown, deactivated and phone-less accounts look exactly the same, and nothing is sent', { skip }, async () => {
  const { user } = await auth.register(ana); const ok = await rec.start({ email: 'ghost@example.com' }, 'a'); const real = await rec.start({ email: ana.email, channel: 'sms' }, 'b'); assert.deepEqual(ok, real);
  const msg = async (email) => rec.verify({ email, code: '123456' }, 'c').catch((e) => e.message); assert.equal(await msg('ghost@example.com'), await msg(ana.email));
  const again = async (email) => rec.start({ email }, 'd').catch((e) => e.message.replace(/\d+/, 'N')); assert.equal(await again('ghost@example.com'), await again(ana.email));
  await pool.query("UPDATE users SET status='deactivated' WHERE id=?", [user.id]); clock += 61_000; await rec.start({ email: ana.email }, 'e'); await new Promise((r) => setTimeout(r, 150)); assert.equal(out.length, 0);
});
test('limits: 1 a minute, 5 a day per email, 30 an hour per visitor', { skip }, async () => {
  for (let i = 0; i < 5; i++) { await rec.start({ email: ana.email }, `v${i}`); await assert.rejects(rec.start({ email: ana.email }, 'z'), (e) => e.status === 429); clock += 61_000; }
  await assert.rejects(rec.start({ email: ana.email }, 'y'), (e) => /amanhã/.test(e.message)); clock += 86_400_000; await rec.start({ email: ana.email }, 'y');
  for (let i = 0; i < 30; i++) await rec.start({ email: `n${i}@example.com` }, 'same'); await assert.rejects(rec.start({ email: 'other@example.com' }, 'same'), (e) => e.status === 429);
  const [[n]] = await pool.query("SELECT COUNT(*) n FROM throttles WHERE id LIKE '%@%'"); assert.equal(n.n, 0);
});
test('SMS goes to the phone of the account; the phone only changes with the password', { skip }, async () => {
  const { user } = await auth.register(ana); await assert.rejects(auth.updateProfile(user.id, { phone: '923456789' }), (e) => e.status === 401);
  assert.deepEqual((await auth.updateProfile(user.id, { name: 'Ana B', phone: '923456789', password: ana.password })).changed, ['Telefone', 'Nome']); assert.deepEqual((await auth.updateProfile(user.id, { phone: '923456789' })).changed, []);
  await rec.start({ email: ana.email, channel: 'sms' }, 'ip'); await settle(1); const [k, to, text] = out[0]; assert.deepEqual([k, to], ['sms', '923456789']); assert.ok((await rec.verify({ email: ana.email, code: /(\d{6})/.exec(text)[1] }, 'ip')).token);
});
test('not configured: says so, without looking at the account', { skip }, async () => {
  const off = createRecovery(pool, { auth, sms: createSms({}), mailer: createMailer(pool, { smtpUrl: '' }) }); assert.deepEqual(off.channels(), { email: false, sms: false });
  for (const channel of ['email', 'sms']) await assert.rejects(off.start({ email: ana.email, channel }, 'ip'), (e) => e.status === 503);
});
test('a code is never kept in the email log, even when sending fails', { skip }, async () => {
  const m = createMailer(pool, { smtpUrl: 'smtp://127.0.0.1:1' }); await m.send(ana.email, 'password_code', { name: 'Ana', code: '918273', minutes: 10 });
  const [[r]] = await pool.query('SELECT * FROM mail_log'); assert.equal(r.retry, 0); assert.ok(!JSON.stringify(r).includes('918273'));
});
test('SMS gateway: numbers, request and errors', async () => {
  assert.deepEqual(['923 456 789', '+244923456789', '00351912345678', '244923456789', '123', ''].map(normalizePhone), ['+244923456789', '+244923456789', '+351912345678', '+244923456789', null, null]);
  let got, status = 200; const s = http.createServer((q, r) => { let b = ''; q.on('data', (d) => { b += d; }); q.on('end', () => { got = [q.headers.authorization, JSON.parse(b)]; r.statusCode = status; r.end(); }); }); await new Promise((r) => { s.listen(0, '127.0.0.1', r); });
  const g = createSms({ SMS_API_URL: `http://127.0.0.1:${s.address().port}/x`, SMS_API_KEY: 'k', SMS_SENDER: 'FLW', SMS_FIELD_TEXT: 'message' });
  assert.equal(await g.send('923456789', 'oi'), true); assert.deepEqual(got, ['Bearer k', { to: '+244923456789', message: 'oi', from: 'FLW' }]); status = 500; await assert.rejects(g.send('923456789', 'oi')); s.close();
  assert.equal(createSms({ SMS_API_URL: 'http://example.com' }).configured, false);
});
