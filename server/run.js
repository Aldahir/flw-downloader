// Spawn helper: never uses a shell, so user input can't inject commands.
// `timeoutMs` (optional) stops a process that takes too long, e.g. a site that never answers yt-dlp.
import { spawn } from 'node:child_process';

export class TimeoutError extends Error {}

export function run(bin, args, { cwd, onLine, signal, timeoutMs = 0 } = {}) {
  return new Promise((resolve, reject) => {
    const p = spawn(bin, args, { cwd, signal, windowsHide: true });
    let out = '', err = '', timedOut = false;
    const timer = timeoutMs ? setTimeout(() => { timedOut = true; p.kill(); }, timeoutMs) : null;
    const feed = (buf, isErr) => {
      const s = buf.toString();
      if (isErr) err += s; else out += s;
      if (onLine) s.split(/\r?\n|\r/).filter(Boolean).forEach(onLine);
    };
    p.stdout.on('data', (d) => feed(d, false));
    p.stderr.on('data', (d) => feed(d, true));
    p.on('error', (e) => { clearTimeout(timer); reject(e); });
    p.on('close', (code) => {
      clearTimeout(timer);
      if (timedOut) return reject(new TimeoutError(`O site demorou demasiado a responder (mais de ${Math.round(timeoutMs / 1000)} s). Tenta de novo daqui a pouco.`));
      return code === 0 ? resolve(out) : reject(new Error(err.trim().split('\n').slice(-3).join('\n') || `exit ${code}`));
    });
  });
}
