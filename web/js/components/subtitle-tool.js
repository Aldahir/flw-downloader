import { h, icon, fill } from '../lib/dom.js';
import { store } from '../lib/store.js';
import { isPro, proOnly } from '../lib/limits.js';
import { FilePicker } from './file-picker.js';
import { TranscribeForm, SubtitleReview } from './subtitle-review.js';

// Transcription (Whisper), translation to English and subtitles: a Pro feature. Nothing is burnt into a video
// before the person reviews (and edits, if needed) the text and approves it.
export function SubtitleTool(ctx) {
  const body = h('div', {});
  let picker = null, form = null, review = null, current = '';
  function draw() {
    if (!isPro()) {
      review?.destroy(); review = null; form = null; current = '';
      return fill(body, h('div', { class: 'card empty' },
        icon('lock', 'big'), h('h3', {}, 'Transcrição e legendas são do plano Pro'),
        h('p', {}, 'Transcreve com IA, traduz para inglês, corrige o texto e só depois grava as legendas no vídeo.'),
        h('div', { class: 'row', style: 'justify-content:center' },
          h('a', { class: 'btn', href: '#/precos' }, icon('zap'), 'Ver preços'),
          store.user ? null : h('button', { class: 'btn line', onclick: proOnly(() => draw()) }, 'Entrar'))));
    }
    picker ??= FilePicker({ onChange: draw });
    const sel = picker.value();
    if (!sel) return fill(body, picker.el);
    const key = `${sel.id}/${sel.file}`;
    if (key !== current) { review?.destroy(); form = TranscribeForm({ jobId: sel.id, file: sel.file }); review = SubtitleReview({ jobId: sel.id, file: sel.file }); current = key; }
    fill(body, picker.el, form.el, review.el);
  }
  ctx.on('jobs', () => { if (isPro() && form) { form.draw(); review.refresh(); } });
  ctx.on('limits', draw);
  ctx.cleanup(() => review?.destroy());
  draw();
  return h('div', { class: 'panel' }, h('h2', {}, 'Legendas'),
    h('p', {}, 'Transcreve o áudio com Whisper, traduz para inglês, revê e corrige o texto, e grava as legendas no vídeo depois de as aprovares.'), body);
}
