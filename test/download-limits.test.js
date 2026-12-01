import test, { after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { createDownloadLimits, subjectOf, today } from '../server/download-limits.js';
import { QuotaError } from '../server/errors.js';
import { testPool as pool, skip, clean } from './db-helper.js';

const FREE = { perDay: 5, hqPerDay: 1 };
let limits;
beforeEach(async () => { if (skip) return; await clean(); limits = createDownloadLimits(pool); });
after(() => pool.end());

test('subjects: accounts by id, visitors by IP hash; days in Luanda time', () => {
  assert.equal(subjectOf({ userId: 'abc', ipHash: 'x' }), 'u:abc');
  assert.equal(subjectOf({ ipHash: 'ff' }), 'ip:ff');
  assert.equal(today(Date.parse('2026-01-01T23:30:00Z')), '2026-01-02'); // 00:30 in Luanda
});

test('free plan: 5 downloads a day, only 1 in high quality', { skip }, async () => {
  const s = 'u:one';
  await limits.reserve(s, FREE, { kind: 'video', height: '' }); // the high-quality one
  await assert.rejects(limits.reserve(s, FREE, { kind: 'video', height: 1080 }), (e) => e instanceof QuotaError && e.code === 'daily_hq_used');
  for (let i = 0; i < 4; i++) await limits.reserve(s, FREE, { kind: 'video', height: 720 });
  await assert.rejects(limits.reserve(s, FREE, { kind: 'audio' }), (e) => e.code === 'daily_downloads_exceeded');
  assert.deepEqual(await limits.usage(s), { downloads: 5, hq: 1 });
  const st = await limits.status(s, FREE);
  assert.equal(st.downloadsLeft, 0); assert.equal(st.hqLeft, 0);
});

test('a playlist counts each video, and cannot exceed what is left', { skip }, async () => {
  await limits.reserve('u:p', FREE, { kind: 'video', height: 720, playlist: true, limit: 4 });
  await assert.rejects(limits.reserve('u:p', FREE, { kind: 'video', height: 720, playlist: true, limit: 2 }), QuotaError);
  await limits.reserve('u:p', FREE, { kind: 'video', height: 720, playlist: true, limit: 1 });
});

test('release gives the slot back once (failed or cancelled download)', { skip }, async () => {
  const b = await limits.reserve('u:r', FREE, { kind: 'video', height: '' });
  await b.release(); await b.release();
  assert.deepEqual(await limits.usage('u:r'), { downloads: 0, hq: 0 });
  await limits.reserve('u:r', FREE, { kind: 'video', height: '' }); // high quality is available again
});

test('no rules (Pro) means no limit and nothing recorded', { skip }, async () => {
  for (let i = 0; i < 10; i++) await limits.reserve('u:pro', null, { kind: 'video', height: '' });
  assert.deepEqual(await limits.usage('u:pro'), { downloads: 0, hq: 0 });
  assert.deepEqual(await limits.status('u:pro', null), { limited: false });
});
