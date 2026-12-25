import test from 'node:test';
import assert from 'node:assert/strict';
import { friendly, hidePaths } from '../server/errors.js';

test('maps common yt-dlp errors to plain language', () => {
  assert.match(friendly(new Error('ERROR: Private video. Sign in')).message, /privado/);
  assert.match(friendly(new Error('ERROR: [youtube] x: Video unavailable')).message, /já não está disponível/);
  assert.match(friendly(new Error('HTTP Error 429: Too Many Requests')).message, /429/);
  assert.match(friendly(new Error('ERROR: Unsupported URL: https://x')).message, /não é suportado/);
});

test('a missing format is not reported as a network failure', () => {
  assert.match(friendly(new Error('WARNING: Unable to download webpage: HTTP Error 400\nERROR: Requested format is not available')).message, /formato ou a qualidade/);
});

test('unknown errors keep the raw text for the technical details', () => {
  const f = friendly(new Error('weird failure'));
  assert.equal(f.raw, 'weird failure');
  assert.match(f.message, /inesperado/);
});
test('details never show folders of the server', () => {
  for (const s of ['spawn C:\\Users\\Some One\\Links\\yt-dlp.exe ENOENT', 'open "C:/Users/me/app/downloads/a b.mp4": denied', '/home/me/app/x.mp4: No such file', "ENOENT: open '/var/lib/flw app/x'"]) { const o = hidePaths(s); assert.ok(o.includes('[caminho]') && !/Users|Some|home|var|downloads/.test(o), o); }
  assert.equal(hidePaths('ERROR: Unsupported URL: https://site.ao/a/b/c.mp4'), 'ERROR: Unsupported URL: https://site.ao/a/b/c.mp4'); assert.equal(hidePaths('10/20 done'), '10/20 done'); assert.equal(hidePaths(null), null);
  assert.ok(!friendly(new Error('boom at C:\\srv\\x.js')).raw.includes('srv'));
});
