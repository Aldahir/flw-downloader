import test, { after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { createAuth } from '../server/auth.js';
import { createActivation } from '../server/activation.js';
import { createTickets } from '../server/tickets.js';
import { createCampaigns } from '../server/campaigns.js';
import { createNewsletter } from '../server/newsletter.js';
import { createPayments } from '../server/payments.js';
import { createMailer } from '../server/mailer.js';
import { sweepPersonalData } from '../server/retention.js';
import { planLines } from '../server/email-templates.js';
import { testPool as pool, skip, clean } from './db-helper.js';

const ana = { name: 'Ana', email: 'ana@example.com', password: 'password 123' }, client = { device: 'd', os: 'o', browser: 'b' };
let box, mailer, auth, act, tickets, campaigns, clock;
beforeEach(async () => {
  if (skip) return; await clean(); box = []; clock = Date.now();
  mailer = { configured: true, async send(to, t, data) { box.push({ to, t, data }); return { sent: true }; }, async admins(t, data) { box.push({ to: 'team', t, data }); }, async enqueue(list, t) { list.forEach((x) => box.push({ to: x.to, t, data: x.data })); }, async flush() { return 0; } };
  auth = createAuth(pool, { now: () => clock, notify: () => {} }); act = createActivation(pool, { auth, mailer, now: () => clock });
  tickets = createTickets(pool, mailer, { now: () => clock }); campaigns = createCampaigns(pool, mailer);
});
after(async () => { await pool?.end(); });
const code = () => box.filter((m) => m.t === 'account_activation').at(-1).data.code;
const pending = async (u = ana) => { const r = await auth.register(u, client, { pending: true }); await act.sendCode(u.email); return r; };

test('a new account only works after the code and the password', { skip }, async () => {
  const r = await pending(); assert.equal(r.token, null);
  await assert.rejects(auth.login(ana, client), (e) => e.status === 403 && e.extra.activate === true);
  await assert.rejects(act.activate({ ...ana, code: code() === '000000' ? '000001' : '000000' }, client, 'ip'), /Código errado/);
  await assert.rejects(act.activate({ ...ana, password: 'other password', code: code() }, client, 'ip'), /palavra-passe/);
  const ok = await act.activate({ ...ana, code: code() }, client, 'ip');
  assert.ok(ok.token); assert.equal((await auth.userFromToken(ok.token)).email, ana.email); assert.ok(box.some((m) => m.t === 'welcome'));
  await assert.rejects(act.activate({ ...ana, code: code() }, client, 'ip'), /Código errado/); // used once
  await assert.rejects(auth.register(ana, client, { pending: true })); // an active account is never overwritten
});
test('activation code: 5 tries, 30 minutes, one a minute', { skip }, async () => {
  await pending(); const c = code(), wrong = c === '111111' ? '222222' : '111111';
  for (let i = 0; i < 5; i++) await assert.rejects(act.activate({ ...ana, code: wrong }, client, 'ip'));
  await assert.rejects(act.activate({ ...ana, code: c }, client, 'ip'), /Código errado/);
  assert.equal(await act.sendCode(ana.email), false);
  clock += 61_000; assert.equal(await act.sendCode(ana.email), true); const c2 = code();
  clock += 31 * 60_000; await assert.rejects(act.activate({ ...ana, code: c2 }, client, 'ip'), /Código errado/);
});
test('signing up again before activating replaces the password; abandoned accounts are removed after 7 days', { skip }, async () => {
  await pending(); await auth.register({ ...ana, password: 'new password 9' }, client, { pending: true });
  const c = code(); await assert.rejects(act.activate({ ...ana, code: c }, client, 'ip'), /palavra-passe/);
  await act.activate({ ...ana, password: 'new password 9', code: c }, client, 'ip');
  await pending({ ...ana, email: 'old@example.com' }); await pool.query("UPDATE users SET created_at = NOW(3) - INTERVAL 8 DAY");
  await sweepPersonalData(pool);
  assert.deepEqual((await pool.query('SELECT email FROM users'))[0].map((u) => u.email), [ana.email]); // only the pending one is gone
});
test('contact: acknowledged without repeating the message, sent to the team, answered once', { skip }, async () => {
  const b = { kind: 'complaint', name: 'Rui\r\nBcc: x', email: 'Rui@Example.com', subject: 'Olá', message: 'O ficheiro não abre no telemóvel.' };
  const { id } = await tickets.create(b, null, 'ip');
  const ack = box.find((m) => m.t === 'complaint_received'); assert.equal(ack.to, 'rui@example.com'); assert.ok(!JSON.stringify(ack.data).includes('ficheiro') && ack.data.name === '');
  assert.equal(box.find((m) => m.t === 'admin_ticket').data.name, 'Rui Bcc: x');
  await tickets.reply(id, 'Corrigido.'); assert.ok(box.some((m) => m.t === 'ticket_reply')); await assert.rejects(tickets.reply(id, 'De novo'), { status: 404 });
  await tickets.create({ ...b, website: 'spam' }, null, 'ip'); assert.equal((await tickets.open()).length, 0);
  for (const bad of [{ kind: 'x' }, { email: 'no' }, { message: 'x' }, { subject: '' }]) await assert.rejects(tickets.create({ ...b, ...bad }, null, 'ip'));
  for (let i = 0; i < 4; i++) await tickets.create({ ...b, email: `p${i}@example.com` }, null, 'ip');
  await assert.rejects(tickets.create(b, null, 'ip'), { status: 429 });
});
test('a refund needs the account and one of its own payments', { skip }, async () => {
  const { user } = await auth.register(ana), other = (await auth.register({ ...ana, email: 'b@example.com' })).user;
  const pay = createPayments(pool, 'unused'); const p = await pay.create(user.id, { kind: 'plan', itemId: 'pro_base' });
  const b = { kind: 'refund', subject: 'Devolver', message: 'Paguei duas vezes o mesmo.', reference: p.reference };
  await assert.rejects(tickets.create(b, null, 'ip'), { status: 401 }); await assert.rejects(tickets.create(b, other, 'ip'));
  await tickets.create(b, user, 'ip'); assert.equal(box.find((m) => m.t === 'refund_received').data.reference, p.reference);
});
test('announcements reach the right people, once', { skip }, async () => {
  const { user } = await auth.register(ana); await auth.register({ ...ana, email: 'p@example.com' }, client, { pending: true });
  await createNewsletter(pool, mailer).subscribe('news@example.com', null); box = [];
  const pol = { terms: true, summary: 'X', date: 'hoje' };
  assert.equal((await campaigns.send('policy_updated', pol, { dryRun: true })).recipients, 1); assert.equal(box.length, 0);
  await campaigns.send('policy_updated', pol); assert.deepEqual(box.map((m) => m.to), [ana.email]);
  await assert.rejects(campaigns.send('policy_updated', pol), { status: 409 }); await assert.rejects(campaigns.send('policy_updated', { summary: 'x' }));
  await campaigns.send('new_plans'); assert.equal(box.at(-1).to, 'news@example.com'); assert.ok(box.at(-1).data.token && box.at(-1).data.plans.length);
  await assert.rejects(campaigns.send('payment_data_changed')); // nobody has a payment to make
  await createPayments(pool, 'unused').create(user.id, { kind: 'plan', itemId: 'pro_base' });
  await campaigns.send('payment_data_changed'); assert.equal(box.at(-1).to, ana.email); assert.ok(!/AO06/.test(JSON.stringify(box.at(-1))));
  mailer.configured = false; await assert.rejects(campaigns.send('new_plans'), { status: 409 }); await assert.rejects(campaigns.send('welcome'), { status: 404 });
});
test('greetings: from 8h in Luanda, once a year, only to whoever asked', { skip }, async () => {
  const { user } = await auth.register(ana); await auth.register({ ...ana, email: 'b@example.com' });
  const s = await auth.settings(user.id); assert.equal(s.greetings, false);
  await auth.saveSettings(user.id, { ...s, birthday: '02-29', greetings: true });
  for (const bad of ['02-30', '13-01', '2-1', '00-10']) await assert.rejects(auth.saveSettings(user.id, { ...s, birthday: bad }));
  const at = (d) => campaigns.greetings(Date.parse(d));
  assert.equal(await at('2026-12-25T06:30:00Z'), 0); assert.equal(await at('2026-12-25T07:00:00Z'), 1); assert.equal(await at('2026-12-25T09:00:00Z'), 0);
  assert.equal(await at('2027-01-01T08:00:00Z'), 1); assert.equal(box.at(-1).data.year, 2027);
  assert.equal(await at('2027-02-28T08:00:00Z'), 1); assert.equal(await at('2028-02-28T08:00:00Z'), 0); assert.equal(await at('2028-02-29T08:00:00Z'), 1);
  assert.deepEqual(box.map((m) => m.t), ['christmas', 'new_year', 'birthday', 'birthday']);
});
test('queued emails are sent once, even when two runs overlap', { skip }, async () => {
  const m = createMailer(pool, { smtpUrl: 'smtp://127.0.0.1:9' }); await m.enqueue([{ to: 'a@example.com', data: { name: 'A' } }], 'christmas');
  const [a, b] = await Promise.all([m.flush(), m.flush()]); assert.equal(a + b, 0);
  assert.equal((await pool.query('SELECT attempts FROM mail_log'))[0][0].attempts, 1);
});
test('the storage notice only lists bigger plans', () => { assert.ok(planLines(0).length >= planLines(6000).length); assert.equal(planLines(1e9).length, 0); });
