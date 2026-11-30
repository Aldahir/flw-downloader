import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import * as subs from '../server/subtitles.js';

const job = () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'flw-subs-'));
  fs.writeFileSync(path.join(dir, 'transcript.srt'), '1\n00:00:00,000 --> 00:00:02,000\nOla mudno\n\n2\n00:00:02,000 --> 00:00:04,000\nsegunda\n');
  fs.writeFileSync(path.join(dir, 'transcript.words.srt'), 'x');
  return dir;
};

test('a fresh transcription is not approved; approving ties it to the content', () => {
  const dir = job();
  assert.equal(subs.isApproved(dir, 'transcript'), false);
  const r = subs.approve(dir, 'transcript');
  assert.equal(r.approved, true); assert.equal(subs.isApproved(dir, 'transcript'), true);
  fs.appendFileSync(path.join(dir, 'transcript.srt'), '\n3\n00:00:05,000 --> 00:00:06,000\nnovo\n'); // e.g. transcribed again
  assert.equal(subs.isApproved(dir, 'transcript'), false);
});

test('saving edits rewrites SRT/VTT/TXT, drops karaoke timing and requires a new approval', () => {
  const dir = job(); subs.approve(dir, 'transcript');
  const r = subs.save(dir, 'transcript', [{ start: 0, end: 2, text: 'Olá mundo' }, { start: 2, end: 4, text: '  ' }]);
  assert.deepEqual(r.cues, [{ start: 0, end: 2, text: 'Olá mundo' }]);
  assert.equal(r.approved, false); assert.equal(r.edited, true); assert.equal(r.hasWords, false);
  assert.match(fs.readFileSync(path.join(dir, 'transcript.vtt'), 'utf8'), /^WEBVTT/);
  assert.equal(fs.readFileSync(path.join(dir, 'transcript.txt'), 'utf8'), 'Olá mundo\n');
});

test('invalid input is refused', () => {
  const dir = job();
  assert.throws(() => subs.save(dir, 'transcript', []), subs.SubtitleError);
  assert.throws(() => subs.save(dir, 'transcript', [{ start: 3, end: 1, text: 'a' }]), subs.SubtitleError);
  assert.throws(() => subs.save(dir, 'transcript', [{ start: 0, end: 1, text: 'a'.repeat(501) }]), subs.SubtitleError);
  assert.throws(() => subs.read(dir, '../etc/passwd'), (e) => e.status === 404);
  assert.throws(() => subs.read(dir, 'translation-en'), (e) => e.status === 404);
});
