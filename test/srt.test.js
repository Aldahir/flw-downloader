import test from 'node:test';
import assert from 'node:assert/strict';
import { parseSrt, groupWords, toSrt, toVtt } from '../server/srt.js';

test('toSrt/toVtt round-trip with parseSrt', () => {
  const cues = [{ start: 1.5, end: 3, text: 'Olá mundo' }, { start: 3661.25, end: 3662, text: 'Adeus' }];
  const srt = toSrt(cues);
  assert.match(srt, /^1\n00:00:01,500 --> 00:00:03,000\nOlá mundo\n\n2\n01:01:01,250 --> 01:01:02,000\nAdeus\n$/);
  assert.deepEqual(parseSrt(srt), cues);
  assert.match(toVtt(cues), /^WEBVTT\n\n00:00:01\.500 --> 00:00:03\.000\nOlá mundo/);
});

test('parseSrt reads cues in seconds', () => {
  const cues = parseSrt('1\n00:00:01,500 --> 00:00:03,000\nHello\nworld\n\n2\n00:01:00,000 --> 00:01:01,250\nBye\n');
  assert.deepEqual(cues, [{ start: 1.5, end: 3, text: 'Hello world' }, { start: 60, end: 61.25, text: 'Bye' }]);
});

test('groupWords splits on 4 words and on long pauses, skipping empty cues', () => {
  const w = (start, end, text) => ({ start, end, text });
  const chunks = groupWords([w(0, 0.1, ''), w(0.1, 0.3, 'a'), w(0.3, 0.5, 'b'), w(0.5, 0.7, 'c'), w(0.7, 0.9, 'd'), w(0.9, 1.1, 'e'), w(5, 5.2, 'f')]);
  assert.deepEqual(chunks.map((c) => c.text), ['a b c d', 'e', 'f']);
  assert.equal(chunks[0].words.length, 4);
});
