import { h } from '../lib/dom.js';
import { DownloadItem } from './download-item.js';

// Keyed list: items are created once and updated in place, so live progress doesn't steal focus or flicker.
// Long lists are drawn in pages of `pageSize`: more rows are added as the end comes into view, so a history
// of thousands of jobs never builds thousands of rows at once. Unchanged rows are not touched.
export function DownloadList({ empty, onOpen, onDelete, pageSize = 40, onEnd = null }) {
  const rows = h('div', { class: 'dl-rows' });
  const sentinel = h('div', { class: 'dl-sentinel', 'aria-hidden': 'true' });
  const root = h('div', { class: 'dl-list' }, rows, sentinel);
  const items = new Map(); const sig = new Map();
  const emptyEl = h('div', { class: 'empty' }, empty);
  let all = [], shown = pageSize;
  const signature = (j) => `${j.status}|${j.progress}|${j.stage}|${j.title}|${j.files?.length}|${j.speed}|${j.queuePosition}|${j.error}`;

  function draw() {
    emptyEl.remove();
    const jobs = all.slice(0, shown);
    const keep = new Set(jobs.map((j) => j.id));
    for (const [id, it] of items) if (!keep.has(id)) { it.el.remove(); items.delete(id); sig.delete(id); }
    jobs.forEach((j, i) => {
      let it = items.get(j.id); const s = signature(j);
      if (!it) { it = DownloadItem(j, { onOpen, onDelete }); items.set(j.id, it); } else if (sig.get(j.id) !== s) it.update(j);
      sig.set(j.id, s);
      if (rows.children[i] !== it.el) rows.insertBefore(it.el, rows.children[i] || null);
    });
    if (!all.length) rows.replaceChildren(emptyEl);
    sentinel.hidden = all.length <= shown && !onEnd;
  }
  const io = new IntersectionObserver((entries) => {
    if (!entries.some((e) => e.isIntersecting)) return;
    if (shown < all.length) { shown += pageSize; draw(); } else onEnd?.();
  }, { rootMargin: '600px 0px' });
  io.observe(sentinel);
  return { el: root, set: (jobs) => { all = jobs; draw(); }, reset: () => { shown = pageSize; }, destroy: () => io.disconnect() };
}
