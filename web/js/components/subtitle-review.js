import { h, icon, fill } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { store } from '../lib/store.js';
import { put } from '../lib/jobs-sync.js';
import { toast } from '../lib/toast.js';
import { isActive } from '../lib/format.js';

// Pro: transcribe/translate a job's media, then REVIEW before anything is burnt into the video.
// The result is only shown for review (and, if the person wants, previewed over the video in the player);
// it can be edited, and must be explicitly approved before the "burn" buttons work (the server checks too).
export const SETS = [['transcript', 'Transcrição'], ['translation-en', 'Tradução (inglês)']];
const opts = { model: 'base', language: 'auto', translate: false, words: false, style: 'classic' };
export const hasSet = (j, base) => !!j?.files?.some((f) => f.name === `${base}.srt`);
const fmtT = (s) => { const m = Math.floor(s / 60); return `${m}:${String(Math.floor(s % 60)).padStart(2, '0')}`; };
export const setTranscribeOptions = (o) => Object.assign(opts, o);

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
      !installed.length ? h('p', { class: 'msg warn' }, 'A transcrição está indisponível de momento. ', store.user?.isAdmin ? h('a', { href: '#/ferramentas/modelos' }, 'Instalar um modelo') : null) : null,
      h('div', { class: 'row' },
        h('div', { style: 'flex:1 1 180px' }, select('model', store.models.map((m) => [m.name, `${m.label}${m.installed ? '' : ' (não instalado)'}`, !m.installed]))),
        h('div', { style: 'flex:1 1 180px' }, select('language', [['auto', 'Idioma: automático'], ['pt', 'Português'], ['en', 'English'], ['es', 'Español'], ['fr', 'Français'], ['de', 'Deutsch'], ['it', 'Italiano']]))),
      h('div', { class: 'row' }, chk('translate', 'Traduzir para inglês'), chk('words', 'Palavra a palavra (karaoke)')),
      busy ? h('div', { class: 'pl-progress' }, h('span', { class: 'mut' }, `${j.stage || 'na fila'}… ${Math.round(j.progress || 0)}%`), h('div', { class: 'bar', role: 'progressbar', 'aria-valuenow': Math.round(j.progress || 0), 'aria-valuemax': 100 }, h('i', { style: `width:${Math.min(100, j.progress || 0)}%` })),
        j.partial?.cues?.length ? h('div', { class: 'live-tx', 'aria-live': 'polite' }, h('span', { class: 'pill run' }, `Ao vivo · ${j.partial.count} frases`), j.partial.cues.slice(-6).map((c) => h('p', {}, h('span', { class: 'mut small' }, `${fmtT(c.start)} `), c.text))) : null)
        : h('div', { class: 'row' }, h('button', { class: 'btn sm', disabled: !installed.length, onclick: start }, icon('captions'), opts.translate ? 'Transcrever e traduzir' : 'Transcrever')),
      h('p', { class: 'mut small' }, 'O resultado aparece abaixo só para revisão. Nada é gravado no vídeo sem a tua aprovação.'));
  }
  async function start() {
    try { await api('/api/transcribe', { body: { id: jobId, file, model: opts.model, language: opts.language, translate: opts.translate, words: opts.words } }); put(await api(`/api/jobs/${jobId}`)); toast('Transcrição iniciada.'); }
    catch (e) { toast(e.message, 'bad'); }
  }
  draw();
  return { el, draw, options: () => ({ ...opts }) };
}

// ---- 2. review, edit, approve, then burn ----
// `media` (optional) links the editor to a player: { seek(t, play?), onTime(fn) -> off, show(cues, label), visible(), setVisible(bool) }.
// The player draws the cues over the video, including unsaved edits; nothing is written into the file.
// `onState({ sets, base })` tells the player which subtitle sets exist and which one is open.
export function SubtitleReview({ jobId, file = '', media = null, onState = null }) {
  const el = h('div', { class: 'card sr-card' });
  let base = null, data = null, cues = [], dirty = false, loadedFor = '', ui = {}, sets = [], listEl = null, offTime = null, nowIdx = -1, renderTo = () => {}, moreObs = null;
  const CHUNK = 150;

  const pushCues = () => media?.show(cues, SETS.find(([b]) => b === base)?.[1] || '');
  const report = () => onState?.({ sets: sets.map(([b]) => b), base });

  async function load(force = false) {
    const j = store.jobs.get(jobId); sets = SETS.filter(([b]) => hasSet(j, b));
    if (!sets.length) { base = null; data = null; cues = []; media?.show([], ''); fill(el); el.hidden = true; report(); return; }
    el.hidden = false;
    if (!sets.some(([b]) => b === base)) base = sets[0][0];
    const key = `${base}:${j.files.find((f) => f.name === `${base}.srt`)?.size}`;
    if (!force && dirty) { draw(); return; } // never throw away unsaved edits
    if (force || key !== loadedFor) {
      try { data = await api(`/api/jobs/${jobId}/subtitles/${base}`); cues = data.cues.map((c) => ({ ...c })); dirty = false; loadedFor = key; }
      catch (e) { fill(el, h('p', { class: 'msg bad' }, e.message)); return; }
    }
    draw(); pushCues(); report();
  }

  function draw() {
    const status = data.approved ? h('span', { class: 'pill ok' }, icon('check'), ' Aprovada') : h('span', { class: 'pill' }, dirty ? 'Alterações por guardar' : 'Por aprovar');
    const saveBtn = h('button', { class: 'btn soft sm', disabled: !dirty, onclick: save }, 'Guardar alterações');
    const approveBtn = h('button', { class: 'btn sm', disabled: dirty || data.approved, onclick: approve }, icon('badge-check'), data.approved ? 'Aprovada' : 'Aprovar estas legendas');
    const row = (c, i) => h('li', { 'data-i': i },
      h('button', { class: 'cue-t', type: 'button', title: media ? 'Ir para este momento' : '', onclick: () => media?.seek(c.start, true) }, `${fmtT(c.start)}–${fmtT(c.end)}`),
      h('textarea', { class: 'input cue-x', rows: 2, 'aria-label': `Legenda ${i + 1}, de ${fmtT(c.start)} a ${fmtT(c.end)}`, maxlength: 500,
        onfocus: () => media?.seek(c.start, false),
        oninput: (e) => { c.text = e.target.value; pushCues(); if (!dirty) markDirty(); } }, c.text));
    // A long video can have thousands of lines: draw them in blocks of CHUNK as the list is scrolled.
    const more = h('li', { class: 'cue-more', 'aria-hidden': 'true' });
    listEl = h('ol', { class: 'cues' });
    renderTo = (n) => { const upto = Math.min(cues.length, n); while (listEl.children.length - (more.isConnected ? 1 : 0) < upto) { const i = listEl.children.length - (more.isConnected ? 1 : 0); listEl.insertBefore(row(cues[i], i), more.isConnected ? more : null); } if (upto < cues.length) listEl.append(more); else more.remove(); };
    renderTo(CHUNK);
    moreObs?.disconnect(); moreObs = new IntersectionObserver((e) => { if (e.some((x) => x.isIntersecting)) renderTo(listEl.children.length - 1 + CHUNK); }, { root: listEl, rootMargin: '300px' });
    moreObs.observe(more);
    nowIdx = -1;
    const burnBtns = [h('button', { class: 'btn line sm', disabled: !data.approved, onclick: burn('/api/burn') }, 'Legendas simples (FFmpeg)'),
      h('button', { class: 'btn sm', disabled: !data.approved, onclick: burn('/api/remotion') }, 'Legendas estilizadas (Remotion)')];
    ui = { status, saveBtn, approveBtn, burnBtns };
    const styleSel = h('select', { class: 'input', 'aria-label': 'Estilo', onchange: (e) => { opts.style = e.target.value; } },
      [['classic', 'Estilo clássico'], ['bold', 'Estilo negrito'], ['karaoke', 'Karaoke', !data.hasWords]].map(([v, l, dis]) => h('option', { value: v, selected: opts.style === v, disabled: !!dis }, l)));
    if (opts.style === 'karaoke' && !data.hasWords) opts.style = 'classic';
    fill(el,
      h('div', { class: 'row', style: 'justify-content:space-between' }, h('h3', {}, icon('file-play'), ' Rever e editar legendas'), status),
      sets.length > 1 ? h('div', { class: 'tabs2', role: 'tablist' }, sets.map(([b, l]) => h('button', { type: 'button', role: 'tab', 'aria-selected': String(b === base), onclick: () => setBase(b) }, l))) : null,
      h('p', { class: 'mut small' }, 'A IA pode errar nomes e palavras. Corrige o texto (vês o resultado no vídeo enquanto escreves), guarda e aprova. Só depois podes gravar as legendas no vídeo.', data.edited ? ' Editaste esta transcrição.' : ''),
      media ? h('label', { class: 'chk' }, h('input', { type: 'checkbox', checked: media.visible(), onchange: (e) => { media.setVisible(e.target.checked); } }), 'Mostrar no leitor (pré-visualização, não altera o vídeo)') : null,
      listEl,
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
  // Follow the video: highlight the cue being spoken, and keep it in view unless the person is typing.
  function follow(t) {
    if (!listEl) return;
    const i = cues.findIndex((c) => t >= c.start && t < c.end);
    if (i === nowIdx) return;
    listEl.children[nowIdx]?.classList.remove('now'); nowIdx = i;
    if (i >= 0) renderTo(i + 20); // make sure the line being spoken is drawn
    const li = listEl.children[i]; if (!li) return;
    li.classList.add('now');
    if (!listEl.contains(document.activeElement)) listEl.scrollTo({ top: li.offsetTop - listEl.offsetTop - 40, behavior: 'smooth' });
  }
  if (media) offTime = media.onTime(follow);

  function setBase(b) {
    if (b === base || !sets.some(([x]) => x === b)) return;
    if (dirty && !confirm('Tens alterações por guardar. Descartar?')) return;
    dirty = false; base = b; load(true);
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
  return { el, refresh: () => load(), setBase, hasUnsaved: () => dirty, focus: () => el.querySelector('.cue-x')?.focus(), destroy: () => { offTime?.(); moreObs?.disconnect(); media?.show([], ''); } };
}

