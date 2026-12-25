// Minimal SRT parser -> [{start, end, text}] in seconds.
const toSec = (t) => {
  const m = t.trim().match(/(\d+):(\d+):(\d+)[,.](\d+)/);
  return m ? +m[1] * 3600 + +m[2] * 60 + +m[3] + +m[4] / 1000 : 0;
};
export function parseSrt(srt) {
  return srt.replace(/\r/g, '').split(/\n\n+/).map((block) => {
    const lines = block.trim().split('\n');
    const i = lines.findIndex((l) => l.includes('-->'));
    if (i < 0) return null;
    const [a, b] = lines[i].split('-->');
    return { start: toSec(a), end: toSec(b), text: lines.slice(i + 1).join(' ').trim() };
  }).filter(Boolean);
}

// Group one-word cues into short caption chunks (for karaoke style): max 4 words, split on pauses.
export function groupWords(words, maxWords = 4, gap = 0.8) {
  const chunks = [];
  let cur = [];
  const flush = () => { if (cur.length) { chunks.push({ start: cur[0].start, end: cur[cur.length - 1].end, text: cur.map((w) => w.text).join(' '), words: cur }); cur = []; } };
  for (const w of words) {
    if (!w.text) continue;
    if (cur.length && (w.start - cur[cur.length - 1].end > gap || cur.length >= maxWords)) flush();
    cur.push(w);
  }
  flush();
  return chunks;
}

// Cues -> SRT / WebVTT text (used when the user edits a transcription).
const stamp = (sec, sep) => {
  const ms = Math.max(0, Math.round(Number(sec) * 1000));
  const p = (n, w = 2) => String(n).padStart(w, '0');
  return `${p(Math.floor(ms / 3600000))}:${p(Math.floor(ms / 60000) % 60)}:${p(Math.floor(ms / 1000) % 60)}${sep}${p(ms % 1000, 3)}`;
};
export const toSrt = (cues) => cues.map((c, i) => `${i + 1}\n${stamp(c.start, ',')} --> ${stamp(c.end, ',')}\n${c.text}\n`).join('\n');
export const toVtt = (cues) => `WEBVTT\n\n${cues.map((c) => `${stamp(c.start, '.')} --> ${stamp(c.end, '.')}\n${c.text}\n`).join('\n')}`;
