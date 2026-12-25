import test from 'node:test';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs';
import { createCssBundle, minify } from '../server/css-bundle.js';
import { createUrlCheck, isPublicIp } from '../server/safe-url.js';

const read = (p) => fs.readFileSync(new URL(`../${p}`, import.meta.url), 'utf8');
test('css: one file, smaller, named by its content', () => {
  const b = createCssBundle(new URL('../web/css', import.meta.url).pathname.replace(/^\/([A-Z]:)/i, '$1')); const { css, href } = b.get();
  const sum = ['tokens', 'base', 'components'].reduce((n, f) => n + read(`web/css/${f}.css`).length, 0);
  assert.ok(css.length < sum * 0.95); assert.equal(css.split('{').length, css.split('}').length);
  const html = b.apply(read('web/index.html')); assert.ok(html.includes(href)); assert.ok(!html.includes('/css/base.css'));
  assert.equal(minify('a { width: calc(1px + 2px); } /* x */\n.b > .c { color : red; }'), 'a{width: calc(1px + 2px)}.b > .c{color : red}');
});
test('the player stylesheet on the CDN is the installed version', () => {
  const src = read('web/js/lib/xgplayer.js'); const hash = crypto.createHash('sha384').update(fs.readFileSync(new URL('../node_modules/xgplayer/dist/index.min.css', import.meta.url))).digest('base64');
  assert.ok(src.includes(`sha384-${hash}`)); assert.ok(src.includes(`xgplayer@${JSON.parse(read('node_modules/xgplayer/package.json')).version}/`));
});
test('no inline page-title sizes or per-page heading margins come back', () => {
  const dir = new URL('../web/js/pages/', import.meta.url);
  for (const f of fs.readdirSync(dir)) assert.ok(!/h\('h[12]', \{ style: '(font-size:clamp|margin:40px)/.test(fs.readFileSync(new URL(f, dir), 'utf8')), f);
});
test('links to this server or private networks are refused', async () => {
  for (const ip of ['127.0.0.1', '10.1.2.3', '192.168.1.1', '172.20.0.1', '169.254.169.254', '0.0.0.0', '::1', 'fd00::1', 'fe80::1', '::ffff:127.0.0.1', '::ffff:7f00:1']) assert.equal(isPublicIp(ip), false, ip);
  for (const ip of ['8.8.8.8', '172.32.0.1', '2606:4700::1111']) assert.equal(isPublicIp(ip), true, ip);
  const ok = createUrlCheck(async (h) => [{ address: h === 'bad.example' ? '10.0.0.1' : '93.184.216.34' }]);
  assert.equal(await ok('https://good.example/v'), true); assert.equal(await ok('https://bad.example/v'), false);
  for (const u of ['http://127.0.0.1:3306/', 'http://[::1]/', 'http://2130706433/', 'http://0x7f.1/', 'http://[::ffff:127.0.0.1]/', 'file:///etc/passwd', 'ftp://x.ao', 'x']) assert.equal(await ok(u), false, u);
});
