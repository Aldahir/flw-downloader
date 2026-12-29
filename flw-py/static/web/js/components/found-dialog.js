import { h, icon } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { fmtSize, fmtDur } from '../lib/format.js';
import { addJob } from '../lib/jobs-sync.js';
import { toast } from '../lib/toast.js';
import { store, prefs } from '../lib/store.js';
import { loadLimits, isPro } from '../lib/limits.js';
import { heights, entryUrl } from '../lib/formats.js';

// "Vídeo encontrado": escolher a qualidade (ou só áudio) e pedir o download. Uma playlist pede um download por vídeo.
export function openFound({ url, info, onStarted = null }) {
  const dlg = h('dialog', { 'aria-labelledby': 'found-title' }); document.body.append(dlg);
  const close = () => { dlg.close(); dlg.remove(); };
  const isList = info.type === 'playlist';
  const entries = isList ? info.entries.map((e) => ({ url: entryUrl(e), title: e.title || entryUrl(e) })).filter((e) => e.url).slice(0, 100) : [];
  const quals = isList ? [{ height: 1080 }, { height: 720 }, { height: 480 }] : heights(info.formats);
  const rows = [
    { v: '', label: 'Melhor qualidade', sub: !isList && quals[0] ? `até ${quals[0].height}p` : '', size: isList ? 0 : quals[0]?.size, ic: 'play' },
    ...quals.map((q) => ({ v: String(q.height), label: isList ? `Até ${q.height}p` : q.height >= 720 ? `Vídeo HD · ${q.height}p` : `Vídeo SD · ${q.height}p`, size: q.size, ic: 'film' })),
    { v: 'audio', label: 'Só áudio', sub: 'No formato original; podes converter para MP3 quando terminar', ic: 'captions' },
  ];
  const p = prefs();
  const preferred = p.kind === 'audio' ? 'audio' : p.height ? String(quals.map((q) => q.height).find((x) => x <= p.height) || '') : '';
  const choice = { v: preferred, touched: false };

  const limit = h('input', { class: 'input', type: 'number', min: 1, max: entries.length || 1, value: entries.length || 1, style: 'width:96px', 'aria-label': 'Quantos vídeos descarregar' });
  const err = h('p', { class: 'msg bad', role: 'alert', hidden: true });
  const quota = h('div', {});
  const go = h('button', { class: 'btn' }, icon('download'), 'Descarregar');
  const opts = h('div', { class: 'opts', role: 'radiogroup', 'aria-label': 'Qualidade' });
  const proLink = () => h('a', { href: '#/precos', onclick: close, style: 'font-weight:700' }, 'Ver planos Pro →');
  const usage = () => (store.limits?.usage.limited ? store.limits.usage : null);
  // No plano gratuito, um download acima de 720p (ou "melhor qualidade") só uma vez por dia.
  const isHq = (r) => r.v !== 'audio' && (!r.v || Number(r.v) > (usage()?.max_height || 720));

  function draw() {
    const d = usage();
    const locked = (r) => !!d && isHq(r) && d.hq_left <= 0;
    if (locked(rows.find((r) => r.v === choice.v) || rows[0])) choice.v = rows.find((r) => !locked(r) && r.v !== 'audio')?.v ?? 'audio';
    opts.replaceChildren(...rows.map((r) => {
      const lock = locked(r);
      return h('label', { class: `opt${lock ? ' locked' : ''}` },
        h('span', { class: 'oi' }, icon(lock ? 'lock' : r.ic)),
        h('span', {}, h('b', {}, r.label, lock ? h('span', { class: 'pill pro-pill' }, 'Pro') : null), r.sub ? h('div', { class: 'mut small' }, r.sub) : null,
          d && isHq(r) && !lock ? h('div', { class: 'small hq-note' }, 'Usa o teu download em qualidade máxima de hoje') : null),
        h('span', { class: 'mut small' }, r.size ? `≈ ${fmtSize(r.size)}` : ''),
        h('input', { type: 'radio', name: 'q', value: r.v, checked: r.v === choice.v, disabled: lock, onchange: () => { choice.v = r.v; } }));
    }));
    if (!d) return quota.replaceChildren();
    if (isList) limit.max = Math.max(1, Math.min(entries.length, d.downloads_left));
    if (Number(limit.value) > Number(limit.max)) limit.value = limit.max;
    const none = d.downloads_left <= 0;
    go.disabled = none;
    quota.replaceChildren(h('div', { class: `msg ${none ? 'bad' : 'warn'} quota` },
      none ? h('span', {}, h('b', {}, `Já fizeste os ${d.per_day} downloads gratuitos de hoje. `), 'Voltam amanhã. ', proLink())
        : h('span', {}, h('b', {}, `Plano gratuito: ${d.downloads_left} de ${d.per_day} downloads disponíveis hoje`), ` · qualidade máxima: ${d.hq_left > 0 ? 'ainda disponível (1 por dia)' : `já usada hoje, até ${d.max_height}p`}. `, proLink())));
  }

  go.onclick = async () => {
    go.disabled = true; err.hidden = true;
    const mode = choice.v === 'audio' ? 'audio' : 'video';
    const height = mode === 'video' && choice.v ? Number(choice.v) : undefined;
    const wanted = isList ? entries.slice(0, Math.max(1, Math.min(entries.length, Number(limit.value) || 1))) : [{ url, title: info.title }];
    let started = 0;
    try {
      for (const item of wanted) {
        const { job_id: id } = await api('/api/download', { body: { url: item.url, mode, height } });
        addJob(id, { url: item.url, title: item.title, mode }); started++;
      }
      toast(started > 1 ? `${started} downloads adicionados.` : 'Download adicionado. Acompanha o progresso em baixo.'); close(); onStarted?.(); loadLimits();
    } catch (e) {
      err.replaceChildren(started ? `Ficaram ${started} em curso. ` : '', e.message, ' ', !isPro() && e.status === 429 ? proLink() : '');
      err.hidden = false; go.disabled = false; loadLimits().then(draw);
    }
  };

  const head = isList
    ? h('div', { class: 'found' }, h('div', { class: 'pic' }, icon('film')), h('div', {}, h('h3', {}, info.title), h('div', { class: 'mut small' }, `${info.count} vídeos${info.count > 100 ? ' (máximo de 100 de cada vez)' : ''}`),
      h('label', { class: 'row small', style: 'margin-top:8px' }, 'Primeiros', limit, 'vídeos')))
    : h('div', { class: 'found' }, info.thumbnail ? h('img', { src: info.thumbnail, alt: `Miniatura de ${info.title || 'vídeo'}`, class: 'pic', referrerpolicy: 'no-referrer', width: 160, height: 90 }) : h('div', { class: 'pic' }, icon('film')),
      h('div', {}, h('h3', {}, info.title), h('div', { class: 'mut small' }, [info.uploader !== 'N/D' && info.uploader, info.duration && fmtDur(info.duration)].filter(Boolean).join(' · '))));

  dlg.append(h('div', { class: 'sheet' },
    h('div', { class: 'sheet-head' }, h('h2', { id: 'found-title' }, isList ? 'Playlist encontrada' : 'Vídeo encontrado'), h('button', { class: 'icon-btn dark', 'aria-label': 'Fechar', onclick: close }, icon('x'))),
    head, quota, opts, err,
    h('div', { class: 'sheet-actions' }, h('button', { class: 'btn line', onclick: close }, 'Cancelar'), go)));
  dlg.addEventListener('cancel', () => setTimeout(() => dlg.remove(), 0));
  draw(); dlg.showModal();
  loadLimits().then(() => { if (dlg.isConnected) draw(); });
}
