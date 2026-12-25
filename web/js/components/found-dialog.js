import { h, icon } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { fmtSize, fmtDur } from '../lib/format.js';
import { put } from '../lib/jobs-sync.js';
import { toast } from '../lib/toast.js';
import { store } from '../lib/store.js';
import { loadLimits } from '../lib/limits.js';

// "Vídeo encontrado": pick a quality (or audio only) and start the download.
// On the free plan it shows what is left today (5 downloads, 1 of them above 720p) and locks what isn't allowed.
export function openFound({ url, info, onPlaylist = null, heading = null, onStarted = null }) {
  const dlg = h('dialog', { 'aria-labelledby': 'found-title' }); document.body.append(dlg);
  const isList = !!info.playlist;
  const pref = store.settings; // account defaults: kind and maximum quality
  const choice = { v: '' }; // '' = best, 'audio', or a height
  const quals = isList ? [{ height: 720 }, { height: 480 }] : (info.qualities?.length ? info.qualities : (info.heights || []).map((height) => ({ height })));
  const rows = [
    { v: '', label: 'Melhor qualidade', sub: !isList && quals[0] ? `até ${quals[0].height}p` : '', size: isList ? 0 : quals[0]?.size, ic: 'play' },
    ...quals.map((q) => ({ v: String(q.height), label: isList ? `Até ${q.height}p` : q.height >= 720 ? `Vídeo HD · ${q.height}p` : `Vídeo SD · ${q.height}p`, size: q.size, ic: 'film' })),
    { v: 'audio', label: 'Só áudio (MP3)', sub: 'Sem imagem', ic: 'captions' },
  ].filter((r, i, a) => i === 0 || r.v === 'audio' || a.findIndex((x) => x.v === r.v) === i);
  const limit = h('input', { class: 'input', type: 'number', min: 1, max: 100, value: Math.min(100, info.playlist?.count || 1), style: 'width:96px', 'aria-label': 'Quantos vídeos descarregar' });
  const err = h('p', { class: 'msg bad', role: 'alert', hidden: true });
  const quota = h('div', {});
  const go = h('button', { class: 'btn' }, icon('download'), 'Descarregar');
  const opts = h('div', { class: 'opts', role: 'radiogroup', 'aria-label': 'Qualidade' });
  const close = () => { dlg.close(); dlg.remove(); };

  // A row is "high quality" for the free plan when it's a single video above 720p, or "best" (no cap).
  const isHq = (r) => !isList && r.v !== 'audio' && (!r.v || Number(r.v) > 720);
  const proLink = (t = 'Ver planos Pro') => h('a', { href: '#/precos', onclick: close, style: 'font-weight:700' }, `${t} →`);

  function draw() {
    const d = store.limits?.downloads; const limited = !!d?.limited;
    const locked = (r) => limited && ((isHq(r) && d.hqLeft <= 0) || (isList && !r.v));
    const want = pref?.defaultKind === 'audio' ? 'audio' : pref?.defaultHeight ? String((rows.map((r) => Number(r.v)).filter((x) => x && x <= pref.defaultHeight).sort((a, b) => b - a)[0]) || '') : '';
    if (rows.some((r) => r.v === want) && !rows.some((r) => r.v === choice.v && r.touched)) choice.v = want;
    if (locked(rows.find((r) => r.v === choice.v) || rows[0])) choice.v = rows.find((r) => !locked(r) && r.v !== 'audio')?.v ?? 'audio';
    opts.replaceChildren(...rows.map((r) => {
      const lock = locked(r);
      const note = limited && isHq(r) && !lock ? h('div', { class: 'small hq-note' }, 'Usa o teu download em qualidade máxima de hoje') : null;
      return h('label', { class: `opt${lock ? ' locked' : ''}` },
        h('span', { class: 'oi' }, icon(lock ? 'lock' : r.ic)),
        h('span', {}, h('b', {}, r.label, lock ? h('span', { class: 'pill pro-pill' }, 'Pro') : null), r.sub ? h('div', { class: 'mut small' }, r.sub) : null, note),
        h('span', { class: 'mut small' }, r.size ? `≈ ${fmtSize(r.size)}` : ''),
        h('input', { type: 'radio', name: 'q', value: r.v, checked: r.v === choice.v, disabled: lock, onchange: () => { choice.v = r.v; r.touched = true; } }));
    }));
    if (limited) {
      if (isList) limit.max = Math.max(1, Math.min(100, d.downloadsLeft));
      const none = d.downloadsLeft <= 0;
      go.disabled = none;
      quota.replaceChildren(h('div', { class: `msg ${none ? 'bad' : 'warn'} quota` },
        none ? h('span', {}, h('b', {}, 'Já fizeste os 5 downloads gratuitos de hoje. '), 'Voltam amanhã. ', proLink('Passar para o Pro, sem limite'))
          : h('span', {}, h('b', {}, `Plano gratuito: ${d.downloadsLeft} de ${d.perDay} downloads disponíveis hoje`), ` · qualidade máxima: ${d.hqLeft > 0 ? 'ainda disponível (1 por dia)' : `já usada hoje, até ${d.maxHeight}p`}${isList ? ` · playlists até ${d.maxHeight}p` : ''}. `, proLink())));
    } else quota.replaceChildren();
  }

  go.onclick = async () => {
    go.disabled = true; err.hidden = true;
    try {
      const body = { url, kind: choice.v === 'audio' ? 'audio' : 'video', height: choice.v && choice.v !== 'audio' ? choice.v : '', playlist: isList, title: isList ? info.playlist.title : info.title, limit: limit.value };
      const { id } = await api('/api/download', { body });
      const j = await api(`/api/jobs/${id}`); put(j); loadLimits();
      toast('Download adicionado. Podes acompanhar o progresso no histórico.'); close(); onStarted?.(j);
    } catch (e) {
      err.replaceChildren(e.message, ' ', e.upgrade ? proLink() : null);
      err.hidden = false; go.disabled = false; loadLimits().then(draw);
    }
  };

  const head = isList
    ? h('div', { class: 'found' }, h('div', { class: 'pic' }, icon('film')), h('div', {}, h('h3', {}, info.playlist.title || 'Playlist'), h('div', { class: 'mut small' }, `${info.playlist.count} vídeos${info.playlist.capped ? ' (máximo de 100 por trabalho)' : ''}`),
      h('label', { class: 'row small', style: 'margin-top:8px' }, 'Primeiros', limit, 'vídeos')))
    : h('div', { class: 'found' }, info.thumbnail ? Object.assign(new Image(), { src: info.thumbnail, alt: `Miniatura de ${info.title || 'vídeo'}`, className: 'pic', referrerPolicy: 'no-referrer', loading: 'lazy', decoding: 'async', width: 160, height: 90 }) : h('div', { class: 'pic' }, icon('film')),
      h('div', {}, h('h3', {}, info.title), h('div', { class: 'mut small' }, [info.uploader, info.duration && fmtDur(info.duration)].filter(Boolean).join(' · '))));

  dlg.append(h('div', { class: 'sheet' },
    h('div', { class: 'sheet-head' }, h('h2', { id: 'found-title' }, heading || (isList ? 'Playlist encontrada' : 'Vídeo encontrado')), h('button', { class: 'icon-btn dark', 'aria-label': 'Fechar', onclick: close }, icon('x'))),
    head, onPlaylist ? h('button', { class: 'btn soft sm', onclick: () => { close(); onPlaylist(); } }, icon('layout-grid'), 'Este link também tem uma playlist: ver') : null,
    quota, opts, err,
    h('div', { class: 'sheet-actions' }, h('button', { class: 'btn line', onclick: close }, 'Cancelar'), go)));
  dlg.addEventListener('cancel', () => setTimeout(() => dlg.remove(), 0));
  draw(); dlg.showModal();
  loadLimits().then(() => { if (dlg.isConnected) draw(); }); // fresh numbers (another tab may have downloaded)
  return dlg;
}
