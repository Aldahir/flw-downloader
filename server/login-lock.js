// Login attempts: 8 wrong ones lock that email for 15 minutes. After a lock ends, each further wrong attempt
// locks it for longer: 30 minutes, 1 hour, then 1 day. A correct password clears it, and so does a day without
// attempts after the last lock. Applies to unknown emails too (so it does not reveal which exist). Only a keyed
// hash of the email is stored. The attempt is counted BEFORE the password is checked, so parallel guesses can't
// slip through.
import crypto from 'node:crypto';

export const MAX_FAILS = 8;
export const WAITS_MIN = [15, 30, 60, 1440];
const DAY = 86_400_000;
export const waitText = (ms) => { const m = Math.max(1, Math.ceil(ms / 60_000)); return m >= 1440 ? '1 dia' : m > 60 ? `${Math.ceil(m / 60)} horas` : m === 60 ? '1 hora' : `${m} minuto${m === 1 ? '' : 's'}`; };
const idOf = (email) => crypto.createHmac('sha256', process.env.IP_SECRET || 'flw-login-lock').update(`login:${email}`).digest('hex');

export function createLoginLock(pool, { now = Date.now } = {}) {
  return {
    // -> { locked, waitMs, left } ; `left` = wrong attempts still allowed before a lock
    async attempt(email) {
      const id = idOf(email); const t = now();
      await pool.query('INSERT IGNORE INTO login_locks (id, updated_ms) VALUES (?, ?)', [id, t]); // outside the transaction: avoids deadlocks
      const c = await pool.getConnection();
      try {
        await c.beginTransaction();
        let [[r]] = await c.query('SELECT fails, level, until_ms, updated_ms FROM login_locks WHERE id=? FOR UPDATE', [id]); r ??= { fails: 0, level: 0, until_ms: 0, updated_ms: t };
        const until = Number(r.until_ms);
        if (until > t) { await c.rollback(); return { locked: true, waitMs: until - t, left: 0 }; }
        if (t - Math.max(until, Number(r.updated_ms)) > DAY) r = { fails: 0, level: 0 };
        const fails = r.fails + 1; let { level } = r; let next = 0;
        if (fails >= MAX_FAILS) { next = t + WAITS_MIN[Math.min(level, WAITS_MIN.length - 1)] * 60_000; level = Math.min(level + 1, WAITS_MIN.length - 1); }
        await c.query('UPDATE login_locks SET fails=?, level=?, until_ms=?, updated_ms=? WHERE id=?', [fails, level, next, t, id]);
        await c.commit();
        return { locked: false, lockMs: next ? next - t : 0, left: Math.max(0, MAX_FAILS - fails) };
      } catch (e) { await c.rollback().catch(() => {}); throw e; } finally { c.release(); }
    },
    clear: (email) => pool.query('DELETE FROM login_locks WHERE id=?', [idOf(email)]),
  };
}
