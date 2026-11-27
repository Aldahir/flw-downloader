import { h, icon, fill } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { store } from '../lib/store.js';
import { put } from '../lib/jobs-sync.js';
import { toast } from '../lib/toast.js';
import { isActive } from '../lib/format.js';

// Pro: transcribe/translate a job's media, then REVIEW before anything is burnt into the video.
// The result is only shown for review (and, if the person wants, previewed as a track in the player);
// it can be edited, and must be explicitly approved before the "burn" buttons work (the server checks too).
const SETS = [['transcript', 'Transcrição'], ['translation-en', 'Tradução (inglês)']];
const opts = { model: 'base', language: 'auto', translate: false, words: false, style: 'classic' };
const hasSet = (j, base) => !!j?.files?.some((f) => f.name === `${base}.srt`);
const fmtT = (s) => { const m = Math.floor(s / 60); return `${m}:${String(Math.floor(s % 60)).padStart(2, '0')}`; };
const vttOf = (cues) => {
  const st = (s) => { const ms = Math.round(s * 1000); const p = (n, w = 2) => String(n).padStart(w, '0'); return `${p(Math.floor(ms / 3600000))}:${p(Math.floor(ms / 60000) % 60)}:${p(Math.floor(ms / 1000) % 60)}.${p(ms % 1000, 3)}`; };
  return `WEBVTT\n\n${cues.filter((c) => c.text.trim()).map((c) => `${st(c.start)} --> ${st(c.end)}\n${c.text.trim()}\n`).join('\n')}`;
};

// ---- 1. transcribe / translate ----
export function TranscribeForm({ jobId, file = '' }) {
  const el = h('div', { class: 'card sr-card' });
  const select = (key, list) => h('select', { class: 'input', 'aria-label': key, onchange: (e) => { opts[key] = e.target.value; } }, list.map(([v, l, dis]) => h('option', { value: v, selected: opts[key] === v, disabled: !!dis }, l)));
  const chk = (key, t) => h('label', { class: 'chk' }, h('input', { type: 'checkbox', checked: !!opts[key], onchange: (e) => { opts[key] = e.target.checked; } }), t);
  function draw() {
    const j = store.jobs.get(jobId); const busy = j && isActive(j);
    const installed = store.models.filter((m) => m.installed);
    if (!installed.some((m) => m.name === opts.model)) opts.model = installed[0]?.name || opts.model;
    fill(el, h('h3', {}, icon('captions'), ' Transcrever ou traduzir'),
      !installed.length ? h('p', { class: 'msg warn' }, 'Ainda não tens nenhum modelo Whisper instalado. ', h('a', { href: '#/ferramentas/modelos' }, 'Instalar um modelo')) : null,
      h('div', { class: 'row' },
        h('div', { style: 'flex:1 1 180px' }, select('model', store.models.map((m) => [m.name, `${m.label}${m.installed ? '' : ' (não instalado)'}`, !m.installed]))),
        h('div', { style: 'flex:1 1 180px' }, select('language', [['auto', 'Idioma: automático'], ['pt', 'Português'], ['en', 'English'], ['es', 'Español'], ['fr', 'Français'], ['de', 'Deutsch'], ['it', 'Italiano']]))),
      h('div', { class: 'row' }, chk('translate', 'Traduzir para inglês'), chk('words', 'Palavra a palavra (karaoke)')),
      busy ? h('div', { class: 'pl-progress' }, h('span', { class: 'mut' }, `${j.stage || 'na fila'}… ${Math.round(j.progress || 0)}%`), h('div', { class: 'bar', role: 'progressbar', 'aria-valuenow': Math.round(j.progress || 0), 'aria-valuemax': 100 }, h('i', { style: `width:${Math.min(100, j.progress || 0)}%` })))
        : h('div', { class: 'row' }, h('button', { class: 'btn sm', disabled: !installed.length, onclick: start }, icon('captions'), opts.translate ? 'Transcrever e traduzir' : 'Transcrever')),
      h('p', { class: 'mut small' }, 'O resultado aparece abaixo só para revisão. Nada é gravado no vídeo sem a tua aprovação.'));
  }
  async function start() {
    try { await api('/api/transcribe', { body: { id: jobId, file, model: opts.model, language: opts.language, translate: opts.translate, words: opts.words } }); put(await api(`/api/jobs/${jobId}`)); toast('Transcrição iniciada.'); }
    catch (e) { toast(e.message, 'bad'); }
  }
  draw();
  return { el, draw };
}

// ---- 2. review, edit, approve, then burn ----
export function SubtitleReview({ jobId, file = '', video = null }) {
  const el = h('div', { class: 'card sr-card' });
  let base = null, data = null, cues = [], dirty = false, preview = false, trackUrl = null, loadedFor = '', ui = {};

  const removeTrack = () => { video?.querySelectorAll('track[data-sr]').forEach((t) => t.remove()); if (trackUrl) URL.revokeObjectURL(trackUrl); trackUrl = null; };
  const applyPreview = () => {
    removeTrack(); if (!video || !preview || !cues.length) return;
    trackUrl = URL.createObjectURL(new Blob([vttOf(cues)], { type: 'text/vtt' }));
    const t = h('track', { kind: 'subtitles', label: 'Pré-visualização (não gravada)', srclang: base === 'translation-en' ? 'en' : 'pt', src: trackUrl, default: true, 'data-sr': '1' });
    video.append(t); t.track.mode = 'showing';
  };

  async function load(force = false) {
    const j = store.jobs.get(jobId); const sets = SETS.filter(([b]) => hasSet(j, b));
    if (!sets.length) { base = null; data = null; removeTrack(); fill(el); el.hidden = true; return; }
    el.hidden = false;
    if (!sets.some(([b]) => b === base)) base = sets[0][0];
    const key = `${base}:${j.files.find((f) => f.name === `${base}.srt`)?.size}`;
    if (!force && dirty) return draw(sets); // never throw away unsaved edits
    if (force || key !== loadedFor) {
      try { data = await api(`/api/jobs/${jobId}/subtitles/${base}`); cues = data.cues.map((c) => ({ ...c })); dirty = false; loadedFor = key; }
      catch (e) { fill(el, h('p', { class: 'msg bad' }, e.message)); return; }
    }
    draw(sets); applyPreview();
  }

  function draw(sets) {
    const status = data.approved ? h('span', { class: 'pill ok' }, icon('check'), ' Aprovada') : h('span', { class: 'pill' }, dirty ? 'Alterações por guardar' : 'Por aprovar');
    const saveBtn = h('button', { class: 'btn soft sm', disabled: !dirty, onclick: save }, 'Guardar alterações');
    const approveBtn = h('button', { class: 'btn sm', disabled: dirty || data.approved, onclick: approve }, icon('badge-check'), data.approved ? 'Aprovada' : 'Aprovar estas legendas');
    const list = h('ol', { class: 'cues' }, cues.map((c, i) => h('li', {},
      h('button', { class: 'cue-t', type: 'button', title: video ? 'Ir para este momento' : '', onclick: () => { if (video) { video.currentTime = c.start; video.play().catch(() => {}); } } }, `${fmtT(c.start)}–${fmtT(c.end)}`),
      h('textarea', { class: 'input cue-x', rows: 2, 'aria-label': `Legenda ${i + 1}, de ${fmtT(c.start)} a ${fmtT(c.end)}`, maxlength: 500,
        oninput: (e) => { c.text = e.target.value; if (!dirty) markDirty(); }, onchange: applyPreview }, c.text))));
    const burnBtns = [h('button', { class: 'btn line sm', disabled: !data.approved, onclick: burn('/api/burn') }, 'Legendas simples (FFmpeg)'),
      h('button', { class: 'btn sm', disabled: !data.approved, onclick: burn('/api/remotion') }, 'Legendas estilizadas (Remotion)')];
    ui = { status, saveBtn, approveBtn, burnBtns };
    const styleSel = h('select', { class: 'input', 'aria-label': 'Estilo', onchange: (e) => { opts.style = e.target.value; } },
      [['classic', 'Estilo clássico'], ['bold', 'Estilo negrito'], ['karaoke', 'Karaoke', !data.hasWords]].map(([v, l, dis]) => h('option', { value: v, selected: opts.style === v, disabled: !!dis }, l)));
    if (opts.style === 'karaoke' && !data.hasWords) opts.style = 'classic';
    fill(el,
      h('div', { class: 'row', style: 'justify-content:space-between' }, h('h3', {}, icon('file-play'), ' Rever legendas'), status),
      sets.length > 1 ? h('div', { class: 'tabs2', role: 'tablist' }, sets.map(([b, l]) => h('button', { type: 'button', role: 'tab', 'aria-selected': String(b === base), onclick: () => { if (b === base) return; if (dirty && !confirm('Tens alterações por guardar. Descartar?')) return; dirty = false; base = b; load(true); } }, l))) : null,
      h('p', { class: 'mut small' }, 'A IA pode errar nomes e palavras. Lê, corrige o que for preciso e aprova. Só depois podes gravar as legendas no vídeo.', data.edited ? ' Editaste esta transcrição.' : ''),
      video ? h('label', { class: 'chk' }, h('input', { type: 'checkbox', checked: preview, onchange: (e) => { preview = e.target.checked; applyPreview(); } }), 'Pré-visualizar no leitor (não altera o vídeo)') : null,
      list,
      h('div', { class: 'row sr-actions' }, saveBtn, approveBtn),
      h('div', { class: `sr-burn${data.approved ? '' : ' off'}` },
        h('h3', {}, 'Gravar no vídeo'),
        data.approved ? null : h('p', { class: 'mut small' }, icon('lock'), ' Aprova as legendas para desbloquear.'),
        h('div', { class: 'row' }, h('div', { style: 'flex:1 1 200px' }, styleSel)),
        h('div', { class: 'row' }, burnBtns)));
  }
  // First keystroke: update the status and buttons in place (re-rendering the list would lose the cursor).
  function markDirty() {
    dirty = true; ui.saveBtn.disabled = false; ui.approveBtn.disabled = true; ui.burnBtns.forEach((b) => { b.disabled = true; });
    ui.status.className = 'pill'; ui.status.replaceChildren('Alterações por guardar');
  }

  async function save() {
    try { data = await api(`/api/jobs/${jobId}/subtitles/${base}`, { method: 'PUT', body: { cues } }); cues = data.cues.map((c) => ({ ...c })); dirty = false; toast('Alterações guardadas. Revê e aprova para poderes gravar.'); load(true); }
    catch (e) { toast(e.message, 'bad'); }
  }
  async function approve() {
    if (!confirm('Confirmas que reviste estas legendas e que podem ser gravadas no vídeo?')) return;
    try { data = await api(`/api/jobs/${jobId}/subtitles/${base}/approve`, { body: {} }); toast('Legendas aprovadas.'); load(true); }
    catch (e) { toast(e.message, 'bad'); }
  }
  const burn = (path) => async () => {
    try { await api(path, { body: { id: jobId, file, subtitles: base, style: opts.style } }); put(await api(`/api/jobs/${jobId}`)); toast('A gravar as legendas. O resultado aparece nos ficheiros do trabalho.'); }
    catch (e) { toast(e.message, 'bad'); if (e.status === 409) load(true); }
  };

  load();
  return { el, refresh: () => load(), destroy: removeTrack, hasUnsaved: () => dirty };
}
