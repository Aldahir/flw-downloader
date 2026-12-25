// New accounts are activated with a 6-digit code sent by email. The password is asked again together with the code,
// so someone who registers with another person's email can't have it activated by that person by mistake.
// Only used when email works; otherwise accounts are active at once.
import crypto from 'node:crypto';
import { AuthError } from './auth.js';
import { throttle } from './password-recovery.js';

const MIN = 60_000, TTL = 30 * MIN, TRIES = 5;
const key = (s) => crypto.createHmac('sha256', process.env.IP_SECRET || 'flw-activation').update(s).digest('hex');
const WRONG = 'Código errado ou fora do prazo.';

export function createActivation(pool, { auth, mailer, now = Date.now }) {
  const one = async (sql, a) => (await pool.query(sql, a))[0][0];
  const find = (email) => one("SELECT id, name, email FROM users WHERE email=? AND status='pending'", [String(email || '').trim().toLowerCase()]);
  return {
    required: () => mailer.configured,
    // At most one a minute and 10 a day; silently does nothing beyond that.
    async sendCode(email) {
      const u = await find(email); if (!u) return false;
      if (await throttle(pool, key(`act:${u.email}`), { max: 10, windowMs: 1440 * MIN, gapMs: MIN }, now())) return false;
      const code = String(crypto.randomInt(0, 1_000_000)).padStart(6, '0');
      await pool.query('REPLACE INTO activation_codes (user_id, code_hash, attempts, expires_ms) VALUES (?,?,0,?)', [u.id, key(`code:${u.id}:${code}`), now() + TTL]);
      await mailer.send(u.email, 'account_activation', { name: u.name, code, minutes: TTL / MIN });
      return true;
    },
    async activate({ email, password, code }, client, ipHash) {
      if (await throttle(pool, key(`try:${ipHash}`), { max: 60, windowMs: 60 * MIN }, now())) throw new AuthError('Demasiados pedidos. Tenta de novo mais tarde.', 429);
      const u = await find(email); code = String(code || '').replace(/\D/g, '');
      const r = u && await one('SELECT code_hash FROM activation_codes WHERE user_id=?', [u.id]);
      if (!r || code.length !== 6) throw new AuthError(WRONG);
      const [c] = await pool.query('UPDATE activation_codes SET attempts=attempts+1 WHERE user_id=? AND code_hash=? AND attempts<? AND expires_ms>?', [u.id, r.code_hash, TRIES, now()]);
      if (!c.affectedRows || !crypto.timingSafeEqual(Buffer.from(r.code_hash, 'hex'), Buffer.from(key(`code:${u.id}:${code}`), 'hex'))) throw new AuthError(WRONG);
      try { await auth.checkPassword(u.id, password); } catch { throw new AuthError('A palavra-passe não é a desta conta. Cria a conta de novo.'); }
      const [k] = await pool.query("UPDATE users SET status='active' WHERE id=? AND status='pending'", [u.id]);
      if (!k.affectedRows) throw new AuthError(WRONG);
      await pool.query('DELETE FROM activation_codes WHERE user_id=?', [u.id]);
      mailer.send(u.email, 'welcome', { name: u.name }).catch(() => {});
      return auth.login({ email: u.email, password }, client);
    },
  };
}
