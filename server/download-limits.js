// The free plan's daily download allowance (see PLANS.free.downloads and the Terms): N downloads a day,
// of which only one may be in high quality (above FREE_MAX_HEIGHT, or "best"). Pro plans have none.
// Counted per account, or per (hashed) IP for visitors without one, in Luanda time (UTC+1).
import { FREE_MAX_HEIGHT, downloadCost } from './plans.js';
import { QuotaError } from './errors.js';

export const LUANDA_OFFSET_MS = 60 * 60 * 1000;
export const today = (now = Date.now()) => new Date(now + LUANDA_OFFSET_MS).toISOString().slice(0, 10);
export const subjectOf = ({ userId, ipHash }) => (userId ? `u:${userId}` : ipHash ? `ip:${ipHash}` : 'ip:unknown');

export function createDownloadLimits(pool) {
  const usage = async (subject, day = today()) => {
    const [[r]] = await pool.query('SELECT downloads, hq FROM download_usage WHERE subject=? AND day=?', [subject, day]);
    return { downloads: r?.downloads || 0, hq: r?.hq || 0 };
  };

  return {
    usage,

    // What the person may still do today under `rules` ({ perDay, hqPerDay } or null for no limit).
    async status(subject, rules) {
      if (!rules) return { limited: false };
      const u = await usage(subject);
      return { limited: true, perDay: rules.perDay, hqPerDay: rules.hqPerDay, maxHeight: FREE_MAX_HEIGHT,
        downloadsToday: u.downloads, hqToday: u.hq, downloadsLeft: Math.max(0, rules.perDay - u.downloads), hqLeft: Math.max(0, rules.hqPerDay - u.hq) };
    },

    // Checks and books the cost of a request atomically (two tabs can't both take the last slot).
    // Returns a release() that gives the slot back, used when the download fails or is cancelled.
    async reserve(subject, rules, request) {
      if (!rules) return { release: async () => {} };
      const { count, hq } = downloadCost(request);
      const day = today(); const conn = await pool.getConnection();
      try {
        await conn.beginTransaction();
        await conn.query('INSERT IGNORE INTO download_usage (subject, day) VALUES (?, ?)', [subject, day]);
        const [[u]] = await conn.query('SELECT downloads, hq FROM download_usage WHERE subject=? AND day=? FOR UPDATE', [subject, day]);
        const left = rules.perDay - u.downloads;
        if (count > left) {
          throw new QuotaError(left <= 0
            ? `Já fizeste os ${rules.perDay} downloads gratuitos de hoje. Volta amanhã ou passa para o Pro, sem limite diário.`
            : `Só te ${left === 1 ? 'resta 1 download' : `restam ${left} downloads`} gratuitos hoje. Escolhe menos vídeos ou passa para o Pro.`, 'daily_downloads_exceeded');
        }
        if (hq && u.hq >= rules.hqPerDay) {
          throw new QuotaError(`Já usaste o teu download em qualidade máxima de hoje. Escolhe até ${FREE_MAX_HEIGHT}p, ou passa para o Pro para descarregar sempre na qualidade máxima.`, 'daily_hq_used');
        }
        await conn.query('UPDATE download_usage SET downloads=downloads+?, hq=hq+? WHERE subject=? AND day=?', [count, hq ? 1 : 0, subject, day]);
        await conn.commit();
      } catch (e) { await conn.rollback().catch(() => {}); throw e; }
      finally { conn.release(); }
      let released = false;
      return {
        async release() {
          if (released) return; released = true;
          await pool.query('UPDATE download_usage SET downloads=GREATEST(0, downloads-?), hq=GREATEST(0, hq-?) WHERE subject=? AND day=?', [count, hq ? 1 : 0, subject, day]);
        },
      };
    },
  };
}
