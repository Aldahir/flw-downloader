// The Nginx logs contain visitors' IP addresses: nothing in them may be older than 48 hours.
// access-<hour>.log files are deleted once old enough; error.log (which Nginx can't split by hour) is moved to an
// error-<time>.log copy once an hour and those are deleted too. Set NGINX_LOG_DIR in .env.
import fs from 'node:fs';
import path from 'node:path';

export const LOG_HOURS = 48;
const HOUR = 3_600_000;

export function sweepWebLogs(dir, now = Date.now()) {
  let removed = 0;
  if (!dir || !fs.existsSync(dir)) return removed;
  const err = path.join(dir, 'error.log');
  try {
    const st = fs.statSync(err); const mark = path.join(dir, '.error-rotated');
    const last = fs.existsSync(mark) ? fs.statSync(mark).mtimeMs : 0;
    if (st.size && now - last >= HOUR) { fs.copyFileSync(err, path.join(dir, `error-${new Date(now).toISOString().replace(/[:.]/g, '-')}.log`)); fs.truncateSync(err); fs.writeFileSync(mark, ''); fs.utimesSync(mark, now / 1000, now / 1000); }
  } catch { /* no error log yet, or busy: next time */ }
  for (const f of fs.readdirSync(dir)) {
    if (!/^(access|error)[-\w.]*\.log$/.test(f) || f === 'error.log') continue;
    const p = path.join(dir, f);
    // A file may hold up to an hour of lines before its last write: remove it 46.5 h after that write.
    try { if (now - fs.statSync(p).mtimeMs > (LOG_HOURS - 1.5) * HOUR) { fs.rmSync(p); removed++; } } catch { /* busy: next time */ }
  }
  return removed;
}
