// Loads a stylesheet once, before the app's own CSS (so ours wins) or after it (`after`). With `cdn`, the file comes
// from there (checked with `integrity`) and from this server if that fails. Resolves even on failure.
const done = new Map();
export function loadCss(href, { cdn, integrity, after = false } = {}) {
  if (!done.has(href)) done.set(href, new Promise((resolve) => {
    const add = (src, fail) => {
      const l = document.createElement('link'); l.rel = 'stylesheet'; l.href = src;
      if (src === cdn) { l.integrity = integrity; l.crossOrigin = 'anonymous'; l.referrerPolicy = 'no-referrer'; }
      l.onload = resolve; l.onerror = () => { l.remove(); fail(); };
      const ours = [...document.querySelectorAll('link[rel="stylesheet"]')];
      if (after) (ours.at(-1) || document.head.lastChild).after(l); else if (ours.length) ours[0].before(l); else document.head.append(l);
    };
    const local = () => add(href, () => { done.delete(href); resolve(); });
    if (cdn) add(cdn, local); else local();
  }));
  return done.get(href);
}
