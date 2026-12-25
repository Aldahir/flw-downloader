// Review step for transcriptions and translations. Whisper can get words wrong, so nothing is ever burnt
// into a video until the person has read (and, if needed, edited) the subtitles and approved them.
// The approval is tied to the exact content (a hash): editing or transcribing again requires a new approval.
// State lives in ".subtitles.json" in the job folder (dot files are not listed as downloadable files).
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { parseSrt, toSrt, toVtt } from './srt.js';

export const BASES = ['transcript', 'translation-en'];
export const MAX_CUES = 5000, MAX_TEXT = 500;
const STATE = '.subtitles.json';

export class SubtitleError extends Error { constructor(message, status = 400) { super(message); this.status = status; } }

const srtPath = (dir, base) => path.join(dir, `${base}.srt`);
const hashOf = (text) => crypto.createHash('sha256').update(text).digest('hex');
const readState = (dir) => { try { return JSON.parse(fs.readFileSync(path.join(dir, STATE), 'utf8')); } catch { return {}; } };
const writeState = (dir, s) => fs.writeFileSync(path.join(dir, STATE), JSON.stringify(s));
const checkBase = (base) => { if (!BASES.includes(base)) throw new SubtitleError('Legendas desconhecidas.', 404); };
const current = (dir, base) => {
  checkBase(base);
  try { return fs.readFileSync(srtPath(dir, base), 'utf8'); } catch { throw new SubtitleError('Ainda não há transcrição. Transcreve primeiro.', 404); }
};

export const exists = (dir, base) => BASES.includes(base) && fs.existsSync(srtPath(dir, base));

export function isApproved(dir, base) {
  if (!exists(dir, base)) return false;
  const a = readState(dir)[base];
  return !!a && a.hash === hashOf(fs.readFileSync(srtPath(dir, base), 'utf8'));
}

export function read(dir, base) {
  const text = current(dir, base); const s = readState(dir)[base] || {};
  return { base, cues: parseSrt(text), approved: isApproved(dir, base), approvedAt: isApproved(dir, base) ? s.at : null, edited: !!s.edited,
    hasWords: fs.existsSync(path.join(dir, `${base}.words.srt`)) };
}

// Validates and saves edited cues as SRT, VTT and TXT. The word-by-word (karaoke) timing no longer
// matches edited text, so it is removed. Any previous approval stops counting.
export function save(dir, base, cues) {
  current(dir, base);
  if (!Array.isArray(cues) || !cues.length) throw new SubtitleError('As legendas não podem ficar vazias.');
  if (cues.length > MAX_CUES) throw new SubtitleError(`Demasiadas legendas (máximo ${MAX_CUES}).`);
  const clean = cues.map((c, i) => {
    const start = Number(c?.start), end = Number(c?.end);
    const text = String(c?.text ?? '').replace(/\r/g, '').replace(/\n{2,}/g, '\n').trim();
    if (!Number.isFinite(start) || !Number.isFinite(end) || start < 0 || end <= start) throw new SubtitleError(`A legenda ${i + 1} tem tempos inválidos.`);
    if (text.length > MAX_TEXT) throw new SubtitleError(`A legenda ${i + 1} é demasiado longa (máximo ${MAX_TEXT} caracteres).`);
    return { start, end, text };
  }).filter((c) => c.text).sort((a, b) => a.start - b.start);
  if (!clean.length) throw new SubtitleError('As legendas não podem ficar vazias.');
  fs.writeFileSync(srtPath(dir, base), toSrt(clean));
  fs.writeFileSync(path.join(dir, `${base}.vtt`), toVtt(clean));
  fs.writeFileSync(path.join(dir, `${base}.txt`), `${clean.map((c) => c.text).join('\n')}\n`);
  fs.rmSync(path.join(dir, `${base}.words.srt`), { force: true });
  const s = readState(dir); s[base] = { edited: true }; writeState(dir, s);
  return read(dir, base);
}

export function approve(dir, base) {
  const text = current(dir, base); const s = readState(dir);
  s[base] = { ...(s[base] || {}), hash: hashOf(text), at: Date.now() }; writeState(dir, s);
  return read(dir, base);
}

// A new transcription replaces the file: forget the old "edited" flag (the hash check already voids the approval).
export function resetFor(dir, base) { const s = readState(dir); delete s[base]; try { writeState(dir, s); } catch { /* job folder gone */ } }
