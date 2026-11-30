import test, { after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createAuth } from '../server/auth.js';
import { createPayments, PaymentError } from '../server/payments.js';
import { createKeys } from '../server/api-keys.js';
import { notifyPlanEnds } from '../server/plan-expiry.js';
import { cache } from '../server/cache.js';
import { testPool as pool, skip, clean } from './db-helper.js';

const DAY = 86_400_000;
let auth, pay, u, sent, clock; const mailer = { send: async (to, t, d) => { sent.push([to, t, d.label]); } };
beforeEach(async () => { if (skip) return; await clean(); cache.clear(); sent = []; clock = Date.now(); auth = createAuth(pool, { now: () => clock }); pay = createPayments(pool, fs.mkdtempSync(path.join(os.tmpdir(), 'flw-exp-'))); u = (await auth.register({ name: 'U', email: 'u@example.com', password: 'password 123' })).user.id; });
after(() => pool.end());
const buy = async (itemId, kind = 'plan') => { const r = await pay.create(u, { kind, itemId }); await pay.approve(r.id); };
const ends = async (days) => { await pool.query('UPDATE subscriptions SET renews_at=? WHERE user_id=? ORDER BY id DESC LIMIT 1', [new Date(Date.now() + days * DAY), u]); cache.clear(); };
const left = async () => Math.round(((await auth.subscription(u)).renewsAt - Date.now()) / DAY);

test('a plan that ended gives free limits, without extra storage', { skip }, async () => {
  await buy('pro_base'); await buy('addon_5gb', 'storage_addon');
  let l = await auth.planLimits(u); assert.deepEqual([l.planId, l.downloads, l.storageMB], ['pro_base', null, 10 * 1024]);
  await ends(-0.001); l = await auth.planLimits(u); const s = await auth.subscription(u);
  assert.deepEqual([l.planId, l.priority, l.storageMB, l.downloads.perDay], ['free', false, 1024, 5]); assert.deepEqual([s.status, s.endedPlan, s.renewsAt], ['expired', 'pro_base', null]);
  const keys = createKeys(pool, { planLimitsFor: (id) => auth.planLimits(id) }); const { key } = await keys.create(u, 'k'); assert.equal((await keys.usage(await keys.verify(key))).videos.limit, 5);
});
test('it ends on time even while cached; a plan without an end date stays', { skip }, async () => {
  await buy('pro_base'); assert.equal((await auth.planLimits(u)).planId, 'pro_base');
  clock += 30 * DAY - 60_000; assert.equal((await auth.planLimits(u)).planId, 'pro_base'); clock += 120_000; assert.equal((await auth.planLimits(u)).planId, 'free');
  await pool.query('UPDATE subscriptions SET renews_at=NULL WHERE user_id=?', [u]); cache.clear(); assert.equal((await auth.planLimits(u)).planId, 'pro_base');
});
test('renewing early adds days; after the end it starts over; another plan starts now', { skip }, async () => {
  await buy('pro_base'); await ends(10); await buy('addon_5gb', 'storage_addon'); await buy('pro_base'); assert.equal(await left(), 40); assert.equal((await auth.subscription(u)).storageAddonMb, 5120);
  await buy('pro_max'); assert.equal(await left(), 30);
  await ends(-5); await assert.rejects(pay.create(u, { kind: 'storage_addon', itemId: 'addon_5gb' }), PaymentError);
  await buy('pro_max'); assert.equal(await left(), 30); assert.equal((await auth.subscription(u)).storageAddonMb, 0);
});
test('extra storage asked for before the end is not approved after it', { skip }, async () => {
  await buy('pro_base'); const r = await pay.create(u, { kind: 'storage_addon', itemId: 'addon_5gb' }); await ends(-1);
  await assert.rejects(pay.approve(r.id), (e) => e.status === 409); assert.equal((await pay.mine(u)).find((x) => x.id === r.id).status, 'pending');
});
test('approving the same request twice at once counts once; two requests count twice', { skip }, async () => {
  const r = await pay.create(u, { kind: 'plan', itemId: 'pro_base' }); const x = await Promise.allSettled([1, 2, 3].map(() => pay.approve(r.id)));
  assert.equal(x.filter((y) => y.status === 'fulfilled').length, 1); assert.equal(await left(), 30);
  const [a, b] = [await pay.create(u, { kind: 'plan', itemId: 'pro_base' }), await pay.create(u, { kind: 'plan', itemId: 'pro_base' })]; await Promise.all([pay.approve(a.id), pay.approve(b.id)]); assert.equal(await left(), 90);
});
test('emails: 3 days before and after the end, once each, only for the current plan', { skip }, async () => {
  await buy('pro_base'); await notifyPlanEnds(pool, mailer); assert.equal(sent.length, 0);
  await ends(2); await Promise.all([notifyPlanEnds(pool, mailer), notifyPlanEnds(pool, mailer)]); assert.deepEqual(sent, [['u@example.com', 'plan_expiring', 'Pro Base']]);
  await buy('pro_base'); await notifyPlanEnds(pool, mailer); assert.equal(sent.length, 1); // renewed: the old end no longer matters
  await ends(-1); await notifyPlanEnds(pool, mailer); await notifyPlanEnds(pool, mailer); assert.equal(sent.length, 2); assert.equal(sent[1][1], 'plan_expired');
  await ends(-30); await pool.query('UPDATE subscriptions SET expired_mail_at=NULL'); await notifyPlanEnds(pool, mailer); assert.equal(sent.length, 2);
});
