import { h, icon } from '../lib/dom.js';
import { toast } from '../lib/toast.js';

// Code samples with a tab per language and a copy button. `samples` = [[label, code], ...]
export function CodeTabs(samples) {
  let cur = 0; const pre = h('pre', { class: 'code', tabindex: '0' }); const list = h('div', { role: 'tablist', 'aria-label': 'Linguagem', style: 'display:contents' }); const copyBtn = h('button', { type: 'button', class: 'code-copy', onclick: async () => { try { await navigator.clipboard.writeText(samples[cur][1]); toast('Código copiado.'); } catch { toast('Não consegui copiar. Seleciona o texto à mão.', 'bad'); } } }, icon('copy'), 'Copiar código'); const tabs = h('div', { class: 'code-tabs' }, list, copyBtn); // the copy button sits next to the tab list, not inside it
  const draw = () => {
    pre.replaceChildren(h('code', {}, samples[cur][1]));
    list.replaceChildren(...samples.map(([label], i) => h('button', { type: 'button', role: 'tab', 'aria-selected': String(i === cur), onclick: () => { cur = i; draw(); } }, label)));
  };
  draw();
  return h('div', { class: 'code-box' }, tabs, pre);
}
