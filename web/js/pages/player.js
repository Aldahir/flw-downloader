import { h, icon, fill } from '../lib/dom.js';
import { jobList, store } from '../lib/store.js';
import { mediaOf, fmtSize, isActive } from '../lib/format.js';
import { toast } from '../lib/toast.js';
import { api } from '../lib/api.js';
import { put, watchSaved } from '../lib/jobs-sync.js';
import { isPro, proOnly } from '../lib/limits.js';
import { loadXgplayer, loadHls } from '../lib/xgplayer.js';
import { openFound } from '../components/found-dialog.js';
import { TranscribeForm, SubtitleReview, SETS, hasSet } from '../components/subtitle-review.js';

// Video player built on xgplayer (ByteDance), in Portuguese. Plays files from the history, files from this
// computer and links (MP4/WebM/HLS directly; YouTube, Instagram… are downloaded first). When the browser
// can't decode a file, FFmpeg (WebAssembly) converts it here, in this tab.
// Extra buttons in the control bar: Legendas, Transcrever, Editar and Qualidade (Pro).
const BIG = 1.5e9; // WebAssembly memory is limited; warn before trying
const CODEC_NAMES = { h264: 'H.264', hevc: 'H.265 (HEVC)', av1: 'AV1', vp9: 'VP9', vp8: 'VP8', mpeg4: 'MPEG-4', mpeg2video: 'MPEG-2', wmv3: 'WMV', prores: 'ProRes', aac: 'AAC', mp3: 'MP3', ac3: 'AC-3', eac3: 'E-AC-3', dts: 'DTS', opus: 'Opus', vorbis: 'Vorbis', flac: 'FLAC', pcm_s16le: 'PCM', wmav2: 'WMA', truehd: 'TrueHD' };
const nice = (c) => CODEC_NAMES[c] || (c ? c.toUpperCase() : '');
const safeExt = (name) => { const m = /\.([a-z0-9]{1,5})$/i.exec(name); return m ? m[1].toLowerCase() : 'bin'; };
const AUDIO_RE = /\.(mp3|m4a|aac|wav|flac|ogg|oga|opus)$/i;
const DIRECT_RE = /\.(mp4|m4v|webm|ogv|ogg|mov|mp3|m4a|wav|flac|aac|opus)(\?|#|$)/i;
const HLS_RE = /\.m3u8(\?|#|$)/i;
const qualityLabel = (q) => (q === 'audio' ? 'Só áudio' : q ? `Até ${q}p` : q === 0 ? 'Melhor qualidade' : 'Qualidade original');

// Inline icons for the control bar (Lucide-style, drawn in currentColor).
const SVG = (d) => `<svg viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
const ICONS = {
  flwcc: SVG('<rect x="3" y="5" width="18" height="14" rx="3"/><path d="M10 10.5a2 2 0 1 0 0 3M17 10.5a2 2 0 1 0 0 3"/>'),
  flwtranscribe: SVG('<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3"/>'),
  flwedit: SVG('<path d="M12 20h9"/><path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z"/>'),
  flwquality: SVG('<path d="M4 7h10M18 7h2M4 17h4M12 17h8"/><circle cx="16" cy="7" r="2"/><circle cx="10" cy="17" r="2"/>'),
};
ICONS.flwmore = SVG('<path d="m12 3 1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9Z"/><path d="M19 17v4M17 19h4"/>');
const TIPS = { flwcc: 'Legendas', flwtranscribe: 'Transcrever (Pro)', flwedit: 'Editar legendas (Pro)', flwquality: 'Qualidade (Pro)', flwmore: 'Legendas, transcrição e qualidade' };
const NARROW = 560; // below this player width, our four buttons are grouped under one "Mais" button

export function PlayerPanel(ctx) {
  let ff = null, objectUrls = [], token = 0, xg = null, source = null, review = null, form = null, pendingJob = null;
  const subs = { cues: [], label: '', visible: false, el: null };
  const timeFns = new Set();
  const own = (blobOrFile) => { const u = URL.createObjectURL(blobOrFile); objectUrls.push(u); return u; };
  const killFF = () => { if (ff) { try { ff.terminate(); } catch { /* already gone */ } ff = null; } };
  const destroyPlayer = () => { if (xg) { try { xg.destroy(); } catch { /* ignore */ } xg = null; } subs.el = null; };
  ctx.cleanup(() => { token++; destroyPlayer(); review?.destroy(); objectUrls.forEach((u) => URL.revokeObjectURL(u)); killFF(); });

  // ---- layout ----
  const host = h('div', { class: 'pl-host' });
  const status = h('div', { class: 'pl-status', role: 'status' }); const tools = h('div', { class: 'row' });
  const head = h('div', { class: 'pl-head' });
  const side = h('aside', { class: 'pl-side', 'aria-label': 'Legendas e transcrição' });
  const main = h('div', { class: 'pl-main' }, head, host, status, tools);
  const stage = h('div', { class: 'pl-stage' });
  const input = h('input', { type: 'file', accept: 'video/*,audio/*,.mkv,.avi,.flv,.ts,.mov,.wmv,.mts,.m2ts,.3gp,.ogv,.hevc,.h265', hidden: true, onchange: () => { const f = input.files[0]; if (f) open({ name: f.name, size: f.size, url: own(f), local: true, getBlob: async () => f }); input.value = ''; } });

  // ---- sources: the visitor's device, the history, a link ----
  const historyFiles = () => jobList().filter((j) => !isActive(j)).flatMap((j) => mediaOf(j).map((f) => ({ ...f, job: j.title || j.id, jobId: j.id, quality: j.quality })));
  const fromJob = (f) => ({ name: f.name, size: f.size, url: f.url, jobId: f.jobId, file: f.name, getBlob: async () => (await fetch(f.url)).blob() });
  const histSel = h('select', { class: 'input', 'aria-label': 'Abrir do histórico', onchange: () => { const f = historyFiles()[Number(histSel.value)]; if (f) open(fromJob(f)); histSel.value = ''; } });
  const drawHistory = () => { const files = historyFiles(); histSel.hidden = !files.length; fill(histSel, h('option', { value: '' }, 'Abrir do histórico…'), files.map((f, i) => h('option', { value: i }, `${f.job} · ${fmtSize(f.size)}`))); };
  const linkIn = h('input', { class: 'input', type: 'url', placeholder: 'Link de um vídeo (MP4, M3U8, YouTube, Instagram…)', 'aria-label': 'Link de um vídeo' });
  const linkForm = h('form', { class: 'pl-link', onsubmit: (e) => { e.preventDefault(); openLink(linkIn.value.trim()); } }, icon('link'), linkIn, h('button', { class: 'btn sm', type: 'submit' }, icon('play'), 'Abrir'));
  const bar = h('div', { class: 'pl-bar' }, h('button', { class: 'btn soft sm', onclick: () => input.click() }, icon('folder-open'), 'Ficheiro…'), histSel, linkForm);

  async function openLink(url) {
    let u; try { u = new URL(url); if (!/^https?:$/.test(u.protocol)) throw new Error(); } catch { return toast('Cola um endereço completo, a começar por http:// ou https://', 'bad'); }
    const name = decodeURIComponent(u.pathname.split('/').pop() || u.hostname);
    if (HLS_RE.test(u.pathname)) return open({ name, url, external: true, hls: true });
    if (DIRECT_RE.test(u.pathname)) return open({ name, url, external: true, getBlob: async () => { const r = await fetch(url); if (!r.ok) throw new Error('O site não deixou ler o ficheiro para o converter.'); return r.blob(); } });
    // A page on a platform (YouTube, Instagram, Pinterest…): download it first, then it opens here.
    toast('A analisar o link…');
    try {
      const info = await api('/api/info', { body: { url } });
      openFound({ url, info, heading: 'Descarregar para reproduzir', onStarted: (j) => { pendingJob = j.id; toast('Assim que terminar, o vídeo abre aqui.'); } });
    } catch (e) { toast(e.message, 'bad'); }
  }

  const empty = () => { destroyPlayer(); fill(side); side.hidden = true; fill(stage, h('div', { class: 'pl-drop' }, icon('play', 'big'), h('strong', {}, 'Arrasta um vídeo para aqui'), h('span', { class: 'mut' }, 'ou escolhe um ficheiro, abre um do histórico ou cola um link. Abre mesmo formatos que o navegador não conhece.'))); };

  // ---- the player ----
  async function open(src, { at = 0, play = true } = {}) {
    token++; const my = token; killFF(); review?.destroy(); review = null; form = null; destroyPlayer();
    source = src; fill(tools); fill(status, h('p', { class: 'mut' }, 'A abrir…'));
    fill(head, h('strong', { class: 'pl-title' }, src.name), src.external ? h('span', { class: 'pill' }, 'Link externo') : null, src.converted ? h('span', { class: 'pill ok' }, 'Convertido no navegador') : null,
      src.jobId && !store.user ? h('a', { class: 'btn sm', href: `${src.url}?dl=1`, download: src.name, title: 'Sem conta, o ficheiro é apagado do servidor depois de o guardares', onclick: watchSaved }, icon('download'), 'Guardar e apagar do servidor') : null,
      h('button', { class: 'btn soft sm', onclick: () => { token++; source = null; review?.destroy(); review = null; form = null; fill(head); fill(status); fill(tools); empty(); } }, 'Fechar'));
    fill(stage, h('div', { class: 'pl-grid' }, main, side));
    const box = h('div', { class: 'pl-xg' }); fill(host, box);
    let Player, Hls = null;
    try { Player = await loadXgplayer(); if (src.hls) Hls = await loadHls(); }
    catch (e) { if (my === token) fill(status, h('p', { class: 'msg bad' }, e.message)); return; }
    if (my !== token) return;

    const narrow = box.clientWidth < NARROW;
    const ours = narrow ? ['flwmore'] : ['flwcc', 'flwtranscribe', 'flwedit', 'flwquality'];
    const plugins = [Subtitles(Player), ...ours.map((n, i) => ControlButton(Player, n, i))];
    if (Hls && Hls.isSupported()) plugins.push(Hls);
    const locked = !isPro();
    const clickCfg = (n) => ({ locked: !['flwcc', 'flwmore'].includes(n) && locked, onClick: (plugin) => onControl(n, plugin) });
    xg = new Player({
      el: box, url: src.url, lang: 'pt', fluid: true, autoplay: play, playsinline: true, videoFillMode: 'contain',
      playbackRate: [0.5, 0.75, 1, 1.25, 1.5, 2], download: true, pip: true, cssFullscreen: true, rotate: true,
      screenShot: { saveImg: true, quality: 0.92, type: 'image/png', format: '.png' },
      keyShortcut: true, closeVideoClick: false, startTime: at,
      icons: { screenshotIcon: SVG('<path d="M14.5 4h-5L8 6H5a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-3Z"/><circle cx="12" cy="12.5" r="3.5"/>') },
      ignores: [...(AUDIO_RE.test(src.name) || narrow ? ['screenShot', 'pip', 'rotate'] : []), ...(narrow || (src.jobId && !store.user) ? ['download'] : [])],
      plugins, flwsubs: {}, ...Object.fromEntries(ours.map((n) => [n, clickCfg(n)])),
    });
    window.__flwPlayer = xg; // handy for debugging in the console
    subs.el = () => xg?.getPlugin('flwsubs');
    showSubs();
    xg.on('timeupdate', () => { const t = xg?.currentTime || 0; timeFns.forEach((fn) => fn(t)); });

    // Codec problems: the browser can't play it, or plays the sound without the picture.
    let settled = false;
    const fail = (why) => { if (settled || my !== token) return; settled = true; offerConvert(why); };
    xg.on('error', () => fail('error'));
    xg.on('loadedmetadata', () => {
      if (my !== token) return;
      const v = xg.media;
      if (!AUDIO_RE.test(src.name) && v && v.videoWidth === 0 && !src.hls) return fail('novideo');
      settled = true;
      fill(status, h('p', { class: 'msg ok' }, src.converted ? 'Convertido no navegador. Continua tudo no teu aparelho.' : src.external ? 'A reproduzir diretamente do link.' : 'A reproduzir com o teu navegador, sem converter.'));
    });
    drawSide();
  }

  // ---- control bar buttons ----
  function onControl(name, plugin) {
    if (name === 'flwmore') {
      const lock = !isPro();
      return menu(plugin, 'Mais opções', [
        { label: 'Legendas', sub: 'Ligar, desligar, escolher', onSelect: () => onControl('flwcc', plugin) },
        { label: 'Transcrever no momento', locked: lock, onSelect: () => onControl('flwtranscribe', plugin) },
        { label: 'Editar legendas', locked: lock, onSelect: () => onControl('flwedit', plugin) },
        { label: 'Qualidade', locked: lock, onSelect: () => onControl('flwquality', plugin) },
      ]);
    }
    const job = source?.jobId ? store.jobs.get(source.jobId) : null;
    if (name !== 'flwcc' && !isPro()) return proOnly(() => {})();
    if (!job) {
      if (name === 'flwquality' && source?.external) return toast('Este link reproduz-se diretamente; para outra qualidade, abre a página do vídeo (YouTube, Instagram…) no campo do link.', 'bad');
      return toast(source?.local ? 'Esta função funciona com vídeos do teu histórico. Descarrega o vídeo pelo link para a usar.' : 'Descarrega primeiro o vídeo para usar esta função.', 'bad');
    }
    if (name === 'flwcc') return menu(plugin, 'Legendas', ccItems(job));
    if (name === 'flwtranscribe') return menu(plugin, 'Transcrever no momento', [
      { label: 'Transcrever (idioma original)', sub: 'Whisper, no servidor', onSelect: () => transcribe(false) },
      { label: 'Transcrever e traduzir para inglês', onSelect: () => transcribe(true) },
      { label: 'Opções (modelo, idioma, karaoke)…', onSelect: () => side.querySelector('.sr-card')?.scrollIntoView({ behavior: 'smooth' }) },
    ]);
    if (name === 'flwedit') {
      if (!SETS.some(([b]) => hasSet(job, b))) return menu(plugin, 'Editar legendas', [{ label: 'Ainda não há transcrição', sub: 'Transcreve primeiro', disabled: true }, { label: 'Transcrever agora', onSelect: () => transcribe(false) }]);
      xg?.pause(); side.classList.add('flash'); setTimeout(() => side.classList.remove('flash'), 900);
      try { if (xg?.isFullscreen) xg.exitFullscreen(); if (xg?.isCssfullScreen) xg.exitCssFullscreen(); } catch { /* not in full screen */ }
      side.scrollIntoView({ behavior: 'smooth', block: 'nearest' }); review?.focus();
      return undefined;
    }
    if (name === 'flwquality') return menu(plugin, 'Qualidade', qualityItems(job));
    return undefined;
  }

  function ccItems(job) {
    const sets = SETS.filter(([b]) => hasSet(job, b));
    if (!isPro()) {
      return sets.length
        ? [{ label: 'Desligadas', active: !subs.visible, onSelect: () => setVisible(false) }, ...sets.map(([b, l]) => ({ label: l, sub: 'Ver e editar legendas é Pro', locked: true, onSelect: proOnly(() => {}) }))]
        : [{ label: 'Este vídeo ainda não tem legendas', disabled: true }, { label: 'Transcrever com IA', sub: 'Pro', locked: true, onSelect: proOnly(() => {}) }];
    }
    return [
      { label: 'Desligadas', active: !subs.visible, onSelect: () => setVisible(false) },
      ...sets.map(([b, l]) => ({ label: l, active: subs.visible && review && subs.label === l, sub: 'Pré-visualização (não grava no vídeo)', onSelect: () => { review?.setBase(b); setVisible(true); } })),
      !sets.some(([b]) => b === 'transcript') ? { label: 'Transcrever agora', sub: 'Pro', onSelect: () => transcribe(false) } : null,
      !sets.some(([b]) => b === 'translation-en') ? { label: 'Traduzir para inglês agora', sub: 'Pro', onSelect: () => transcribe(true) } : null,
    ].filter(Boolean);
  }

  function qualityItems(job) {
    const versions = jobList().filter((j) => j.url && j.url === job.url && !isActive(j) && j.status === 'done' && mediaOf(j).length);
    return [
      ...versions.map((j) => { const f = mediaOf(j)[0]; return { label: qualityLabel(j.quality), sub: `${fmtSize(f.size)} · ${new Date(j.createdAt).toLocaleString('pt-PT', { dateStyle: 'short', timeStyle: 'short' })}`, active: j.id === source.jobId,
        onSelect: () => { if (j.id === source.jobId) return; if (review?.hasUnsaved() && !confirm('Tens alterações às legendas por guardar. Mudar de qualidade e descartá-las?')) return; open(fromJob({ ...f, jobId: j.id }), { at: xg?.currentTime || 0 }); } }; }),
      job.url ? { label: 'Descarregar noutra qualidade…', sub: 'Abre aqui quando terminar, no mesmo ponto', onSelect: otherQuality } : null,
    ].filter(Boolean);
  }
  async function otherQuality() {
    const job = store.jobs.get(source.jobId);
    toast('A procurar as qualidades disponíveis…');
    try { const info = await api('/api/info', { body: { url: job.url } }); openFound({ url: job.url, info, heading: 'Descarregar noutra qualidade', onStarted: (j) => { pendingJob = j.id; toast('A descarregar. Quando terminar, o leitor muda para a nova versão.'); } }); }
    catch (e) { toast(e.message, 'bad'); }
  }
  async function transcribe(translate) {
    try {
      const o = form?.options?.() || {};
      await api('/api/transcribe', { body: { id: source.jobId, file: source.file, model: o.model || 'base', language: o.language || 'auto', translate, words: !!o.words } });
      put(await api(`/api/jobs/${source.jobId}`)); setVisible(true);
      toast(translate ? 'A transcrever e traduzir. As legendas aparecem no vídeo para reveres antes de gravar.' : 'A transcrever. As legendas aparecem no vídeo para reveres antes de gravar.');
    } catch (e) { toast(e.message, 'bad'); }
  }

  // A small menu inside the player (so it also works in full screen).
  function menu(plugin, title, items) {
    const root = xg?.root; if (!root) return;
    root.querySelector('.flw-menu')?.remove();
    const close = () => { pop.remove(); document.removeEventListener('pointerdown', outside, true); };
    const outside = (e) => { if (!pop.contains(e.target) && !plugin.root.contains(e.target)) close(); };
    const pop = h('div', { class: 'flw-menu', role: 'menu', 'aria-label': title, onkeydown: (e) => { if (e.key === 'Escape') { close(); plugin.root.focus?.(); } } },
      h('div', { class: 'flw-menu-title' }, title),
      items.map((it) => h('button', { type: 'button', role: 'menuitemradio', 'aria-checked': it.active ? 'true' : 'false', class: `${it.active ? 'on' : ''}${it.locked ? ' locked' : ''}`, disabled: !!it.disabled,
        onclick: (e) => { e.stopPropagation(); close(); it.onSelect?.(); } },
        h('span', { class: 'flw-check' }, it.active ? '✓' : ''), h('span', {}, it.label, it.sub ? h('small', {}, it.sub) : null), it.locked ? h('span', { class: 'flw-pro' }, 'PRO') : null)));
    root.append(pop);
    const r = plugin.root.getBoundingClientRect(), pr = root.getBoundingClientRect();
    pop.style.right = `${Math.max(8, pr.right - r.right - 40)}px`;
    setTimeout(() => document.addEventListener('pointerdown', outside, true), 0);
    pop.querySelector('button:not([disabled])')?.focus();
  }

  // ---- subtitles over the video ----
  function showSubs() { const p = subs.el?.(); p?.set(subs.cues, subs.visible); (xg?.getPlugin('flwcc') || xg?.getPlugin('flwmore'))?.setActive(subs.visible && subs.cues.length > 0); }
  function setVisible(v) { subs.visible = v; showSubs(); side.querySelectorAll('.sr-card input[type=checkbox]').forEach((c) => { c.checked = v; }); }
  const media = {
    seek: (t, play) => { if (!xg) return; xg.currentTime = t; if (play) xg.play(); },
    onTime: (fn) => { timeFns.add(fn); return () => timeFns.delete(fn); },
    show: (cues, label) => { subs.cues = cues; subs.label = label; showSubs(); },
    visible: () => subs.visible, setVisible,
  };

  // ---- side panel: transcribe + review/edit/approve (Pro) ----
  function drawSide() {
    side.hidden = false;
    if (!source?.jobId) return fill(side, h('div', { class: 'card sr-card' }, h('h3', {}, icon('captions'), ' Legendas com IA'),
      h('p', { class: 'mut small' }, source?.external ? 'Este vídeo é reproduzido diretamente do link. Para transcrever, legendar ou escolher outra qualidade, cola o link da página do vídeo (YouTube, Instagram…) e descarrega-o.' : 'Transcrição, legendas e outra qualidade funcionam com vídeos do teu histórico.'),
      h('a', { class: 'btn soft sm', href: '#/' }, icon('download'), 'Descarregar um vídeo')));
    if (!isPro()) {
      review?.destroy(); review = null; form = null;
      return fill(side, h('div', { class: 'card sr-card pro-teaser' },
        h('span', { class: 'pill pro-pill', style: 'justify-self:start;margin:0' }, icon('lock'), ' Pro'),
        h('h3', {}, 'Faz mais com este vídeo'),
        h('ul', { class: 'files price-list' }, ['Mudar de qualidade sem sair do leitor', 'Transcrever e traduzir no momento', 'Ver as legendas no vídeo enquanto as corriges', 'Aprovar antes de gravar no vídeo'].map((t) => h('li', {}, h('span', {}, icon('check'), ' ', t)))),
        h('a', { class: 'btn', href: '#/precos' }, icon('zap'), 'Ver preços')));
    }
    form ??= TranscribeForm({ jobId: source.jobId, file: source.file });
    review ??= SubtitleReview({ jobId: source.jobId, file: source.file, media, onState: () => showSubs() });
    fill(side, review.el, form.el);
    return undefined;
  }

  // ---- codecs: convert in the browser ----
  function offerConvert(why) {
    const big = (source.size || 0) > BIG;
    if (!source.getBlob) { fill(status, h('p', { class: 'msg bad' }, 'O navegador não consegue reproduzir este link. Se for a página de um vídeo, cola-a no campo do link para o descarregar.')); return; }
    fill(status, h('div', { class: 'msg warn' }, h('strong', {}, 'O teu navegador não consegue reproduzir este formato. '),
      why === 'novideo' ? 'O som funciona, mas o vídeo usa um codec que ele não conhece. ' : 'O contentor ou o codec não é suportado. ',
      'Posso converter aqui mesmo, no navegador (descarrega o codec FFmpeg uma vez, cerca de 31 MB). O ficheiro não sai do teu aparelho.',
      big ? h('div', { style: 'margin-top:6px' }, `Este ficheiro é grande (${fmtSize(source.size)}): a conversão no navegador pode falhar por falta de memória. Se acontecer, converte-o com o FFmpeg instalado no teu aparelho.`) : null));
    fill(tools, h('button', { class: 'btn', onclick: convert }, icon('play'), 'Converter e reproduzir'));
  }
  async function engine(my) {
    if (ff) return ff;
    const { FFmpeg } = await import('/vendor/ffmpeg/index.js');
    const f = new FFmpeg();
    await f.load({ coreURL: '/vendor/ffmpeg-core/ffmpeg-core.js', wasmURL: '/vendor/ffmpeg-core/ffmpeg-core.wasm' });
    if (my !== token) { f.terminate(); throw new Error('cancelled'); }
    return (ff = f);
  }
  async function convert() {
    const my = token; const src = source;
    const bar2 = h('div', { class: 'bar indeterminate', role: 'progressbar', 'aria-label': 'Conversão' }, h('i', { style: 'width:0%' })); const label = h('span', { class: 'mut' }, 'A preparar o codec…');
    fill(tools, h('button', { class: 'btn line', onclick: () => { token++; killFF(); offerConvert('error'); } }, 'Cancelar'));
    fill(status, h('div', { class: 'pl-progress' }, label, bar2));
    try {
      const f = await engine(my); const logs = [];
      f.on('log', ({ message }) => logs.push(message));
      f.on('progress', ({ progress }) => { if (my !== token || !(progress > 0)) return; bar2.classList.remove('indeterminate'); bar2.firstChild.style.width = `${Math.min(100, Math.round(progress * 100))}%`; label.textContent = `A converter… ${Math.min(100, Math.round(progress * 100))}%`; });
      label.textContent = 'A ler o ficheiro…';
      const blob = await src.getBlob(); const inName = `in.${safeExt(src.name)}`;
      await f.writeFile(inName, new Uint8Array(await blob.arrayBuffer()));
      await f.exec(['-i', inName, '-t', '0.1', '-f', 'null', '-']).catch(() => {}); // only to learn the streams from the log
      const text = logs.join('\n'); const vc = /Video: (\w+)/.exec(text)?.[1], ac = /Audio: (\w+)/.exec(text)?.[1];
      const hasVideo = !!vc && !/Video: (mjpeg|png)\b.*attached/i.test(text);
      fill(status, h('div', { class: 'pl-progress' }, h('p', {}, [hasVideo && `Vídeo: ${nice(vc)}`, ac && `Áudio: ${nice(ac)}`].filter(Boolean).join(' · ') || 'A converter…'), label, bar2));
      label.textContent = 'A converter…';
      let out, mime, args;
      if (hasVideo) {
        out = 'out.mp4'; mime = 'video/mp4';
        const v = vc === 'h264' ? ['-c:v', 'copy'] : ['-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '26', '-pix_fmt', 'yuv420p'];
        args = ['-i', inName, '-map', '0:v:0', '-map', '0:a:0?', ...v, '-c:a', 'aac', '-b:a', '160k', '-movflags', '+faststart', out];
      } else { out = 'out.m4a'; mime = 'audio/mp4'; args = ['-i', inName, '-vn', '-c:a', 'aac', '-b:a', '192k', out]; }
      const code = await f.exec(args);
      if (my !== token) return;
      if (code !== 0) throw new Error('A conversão falhou. O ficheiro pode estar danificado ou ser demasiado grande para o navegador.');
      const data = await f.readFile(out); await f.deleteFile(inName).catch(() => {}); await f.deleteFile(out).catch(() => {});
      const url = own(new Blob([data], { type: mime }));
      const base = src.name.replace(/\.[^.]+$/, '');
      await open({ ...src, url, name: `${base}.${out.split('.')[1]}`, converted: true, getBlob: async () => new Blob([data], { type: mime }) });
      fill(tools, h('a', { class: 'btn soft', href: url, download: `${base}.${out.split('.')[1]}` }, icon('download'), 'Guardar versão compatível'));
    } catch (e) {
      if (my !== token) return;
      const m = String(e?.message || e);
      fill(status, h('p', { class: 'msg bad', role: 'alert' }, /memory|abort|out of bounds|Aborted/i.test(m) ? 'Faltou memória ao navegador para converter este ficheiro. Experimenta um ficheiro mais pequeno.' : `Não consegui converter: ${m}`));
      fill(tools, h('button', { class: 'btn', onclick: convert }, 'Tentar de novo'));
      killFF();
    }
  }

  // ---- drag and drop ----
  const over = (e) => { e.preventDefault(); stage.classList.add('drag'); };
  stage.addEventListener('dragover', over); stage.addEventListener('dragleave', () => stage.classList.remove('drag'));
  stage.addEventListener('drop', (e) => { e.preventDefault(); stage.classList.remove('drag'); const f = e.dataTransfer.files[0]; if (f) open({ name: f.name, size: f.size, url: own(f), local: true, getBlob: async () => f }); else toast('Arrasta um ficheiro do teu aparelho.', 'bad'); });

  // ---- keep in sync with jobs (new downloads, transcription progress) and the plan ----
  ctx.on('jobs', () => {
    drawHistory();
    if (pendingJob) {
      const j = store.jobs.get(pendingJob);
      if (j && j.status === 'done' && mediaOf(j).length) { const t = xg?.currentTime || 0; const same = source?.jobId && store.jobs.get(source.jobId)?.url === j.url; pendingJob = null; open(fromJob({ ...mediaOf(j)[0], jobId: j.id }), { at: same ? t : 0 }); toast('Pronto: a reproduzir a nova versão.'); }
      else if (j && ['error', 'cancelled'].includes(j.status)) { pendingJob = null; toast('O download não terminou. Vê os detalhes no histórico.', 'bad'); }
    }
    if (source?.jobId && isPro()) { form?.draw(); review?.refresh(); }
  });
  ctx.on('limits', () => { if (!source) return; ['flwtranscribe', 'flwedit', 'flwquality'].forEach((n) => xg?.getPlugin(n)?.setLocked(!isPro())); drawSide(); });

  drawHistory(); empty();
  // Opened from a job ("Reproduzir"): start with that file.
  if (store.selection?.play) {
    const { jobId, file } = store.selection; store.selection = { jobId, file };
    const j = store.jobs.get(jobId); const f = j && mediaOf(j).find((x) => x.name === file);
    if (f) open(fromJob({ ...f, jobId }));
  }
  return h('div', { class: 'panel' }, h('h2', {}, 'Leitor de vídeo'),
    h('p', {}, 'Reproduz vídeos e áudios de qualquer formato, do teu histórico, do teu aparelho ou de um link. Velocidade, captura de ecrã, imagem na imagem e ecrã inteiro. Com o Pro: muda de qualidade, transcreve e edita as legendas sem sair do vídeo.'),
    h('div', { class: 'card pl-card' }, bar, stage, input));
}

// ---- xgplayer plugins ----
// Subtitles drawn over the video from the editor's cues (unsaved edits included). Nothing is burnt in.
function Subtitles(Player) {
  return class FlwSubs extends Player.Plugin {
    static get pluginName() { return 'flwsubs'; }
    static get defaultConfig() { return { position: 'root', index: 5 }; }
    afterCreate() { this.cues = []; this.shown = false; this.text = this.find('span'); this.tick = () => this.update(); this.player.on('timeupdate', this.tick); this.player.on('seeked', this.tick); }
    set(cues, visible) { this.cues = cues || []; this.shown = !!visible; this.update(); }
    update() {
      const t = this.player.currentTime || 0;
      const c = this.shown ? this.cues.find((x) => t >= x.start && t < x.end) : null;
      const txt = c ? c.text.trim() : '';
      if (this.text.textContent !== txt) this.text.textContent = txt;
      this.root.classList.toggle('show', !!txt);
    }
    destroy() { this.player.off('timeupdate', this.tick); this.player.off('seeked', this.tick); }
    render() { return '<xg-flw-subs class="flw-subs" aria-live="polite"><span></span></xg-flw-subs>'; }
  };
}
// A button in the control bar. `locked` shows a PRO badge; clicks go to `onClick(plugin)`.
function ControlButton(Player, name, i) {
  return class extends Player.Plugin {
    static get pluginName() { return name; }
    static get defaultConfig() { return { position: 'controlsRight', index: 20 - i, locked: false, onClick: null }; }
    afterCreate() {
      this.handler = (e) => { e.preventDefault(); e.stopPropagation(); this.config.onClick?.(this); };
      this.keys = (e) => { if (e.key === 'Enter' || e.key === ' ') this.handler(e); };
      this.bind(['click', 'touchend'], this.handler); this.bind('keydown', this.keys);
      this.setLocked(this.config.locked);
    }
    setLocked(v) { this.root.classList.toggle('flw-locked', !!v); this.root.setAttribute('aria-label', `${TIPS[name]}${v ? ' — disponível no Pro' : ''}`); }
    setActive(v) { this.root.classList.toggle('flw-active', !!v); this.root.setAttribute('aria-pressed', v ? 'true' : 'false'); }
    destroy() { this.unbind(['click', 'touchend'], this.handler); this.unbind('keydown', this.keys); }
    render() { return `<xg-icon class="xgplayer-flw xgplayer-${name}" role="button" tabindex="0" aria-label="${TIPS[name]}"><div class="xgplayer-icon">${ICONS[name]}</div><div class="xg-tips">${TIPS[name]}</div><span class="flw-badge" aria-hidden="true">PRO</span></xg-icon>`; }
  };
}
