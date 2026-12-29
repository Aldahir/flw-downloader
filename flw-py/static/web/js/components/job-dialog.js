import { h, fill, icon } from '../lib/dom.js';
import { store, on, platformLabel } from '../lib/store.js';
import { isActive, STATUS } from '../lib/format.js';
import { fileUrl } from '../lib/api.js';
import { removeJob, convertToMp3 } from '../lib/jobs-sync.js';
import { toast } from '../lib/toast.js';

export const askDelete = async (id, job) => {
  const active = isActive(job);
  if (!confirm(active ? 'Cancelar este download?' : 'Apagar este trabalho e o ficheiro no servidor? Não dá para desfazer.')) return false;
  try { await removeJob(id); toast(active ? 'Download cancelado.' : 'Trabalho apagado.'); return true; } catch (e) { toast(e.message, 'bad'); return false; }
};

// Detalhes de um trabalho: ficheiro, erro, converter para MP3, apagar.
export function openJob(id) {
  const dlg = h('dialog', { 'aria-labelledby': 'job-title' }); document.body.append(dlg);
  const close = () => { off(); dlg.close(); dlg.remove(); };
  const draw = () => {
    const j = store.jobs.get(id); if (!j) { close(); return; }
    const active = isActive(j);
    fill(dlg, h('div', { class: 'sheet' },
      h('div', { class: 'sheet-head' }, h('h2', { id: 'job-title', style: 'overflow-wrap:anywhere;font-size:1.2rem' }, j.title || 'Download'), h('button', { class: 'icon-btn dark', 'aria-label': 'Fechar', onclick: close }, icon('x'))),
      h('div', { class: 'row' }, h('span', { class: `pill ${j.status === 'done' ? 'ok' : j.status === 'error' ? 'bad' : active ? 'run' : ''}` }, STATUS[j.status] || j.status), h('span', { class: 'mut small' }, j.kind === 'import' ? 'Conversão para MP3' : platformLabel(j.platform)), j.url ? h('a', { class: 'small', href: j.url, target: '_blank', rel: 'noopener noreferrer' }, 'Abrir origem') : null),
      j.error ? h('p', { class: 'msg bad' }, j.error) : null,
      j.status === 'done' ? h('ul', { class: 'files' }, h('li', {}, h('a', { href: fileUrl(j.id), download: '' }, j.files[0] || 'Ficheiro')))
        : h('p', { class: 'mut' }, active ? 'O ficheiro aparece aqui quando o download terminar.' : j.status === 'expired' ? 'O ficheiro já saiu do servidor. Cola o link outra vez para o descarregar.' : 'Sem ficheiro.'),
      j.status === 'done' && !/\.mp3$/i.test(j.files[0] || '') ? h('button', { class: 'btn soft sm', style: 'justify-self:start', onclick: async (e) => { e.currentTarget.disabled = true; try { await convertToMp3(j.id); toast('A converter para MP3…'); close(); } catch (er) { toast(er.message, 'bad'); draw(); } } }, icon('refresh-cw'), 'Converter para MP3') : null,
      h('div', { class: 'sheet-actions' },
        h('button', { class: 'btn line', onclick: close }, 'Fechar'),
        h('button', { class: 'btn danger', onclick: async () => { if (await askDelete(j.id, j) && dlg.isConnected) close(); } }, icon('trash-2'), active ? 'Cancelar download' : 'Apagar'))));
  };
  const off = on(`job:${id}`, draw);
  dlg.addEventListener('cancel', () => setTimeout(() => { off(); dlg.remove(); }, 0));
  draw(); dlg.showModal();
}
