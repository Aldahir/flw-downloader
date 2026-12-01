// tokens + base + components as one small file: /css/app.<hash>.css. The name changes with the content, so browsers
// and a CDN can keep it forever. index.html keeps the three links (used as they are when this isn't running).
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

export const FILES = ['tokens', 'base', 'components'];
export const minify = (css) => css.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\s+/g, ' ').replace(/\s*([{};,])\s*/g, '$1').replace(/;}/g, '}').trim();

export function createCssBundle(dir) {
  const paths = FILES.map((f) => path.join(dir, `${f}.css`)); let key = '', cur = null;
  const get = () => {
    const k = paths.map((p) => fs.statSync(p).mtimeMs).join();
    if (k !== key) { const css = minify(paths.map((p) => fs.readFileSync(p, 'utf8')).join('\n')); cur = { css, href: `/css/app.${crypto.createHash('sha256').update(css).digest('hex').slice(0, 12)}.css` }; key = k; }
    return cur;
  };
  return {
    get,
    link: () => `<link rel="stylesheet" href="${get().href}">`,
    // Swap the three links of a page for the bundle.
    apply: (html) => html.replace(/(?:<link rel="stylesheet" href="\/css\/(?:tokens|base|components)\.css">\s*){3}/, () => `<link rel="stylesheet" href="${get().href}">\n`),
    route: (req, res) => {
      const b = get(); // an old page asking for an old hash still gets styles, just not cached forever
      res.set('Cache-Control', req.path === b.href ? 'public, max-age=31536000, immutable' : 'no-cache').type('css').send(b.css);
    },
  };
}
