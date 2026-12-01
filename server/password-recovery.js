// "Forgot your password": a 6-digit code by email (default) or SMS, then a new password.
// The answers never tell whether an account exists. Codes last 10 minutes, allow 5 guesses and only one is valid at
// a time; at most one code a minute and 5 a day per email (and 30 an hour per visitor). Only keyed hashes are stored.
import crypto from 'node:crypto';

export class RecoveryError extends Error { constructor(message, status = 400) { super(message); this.status = status; } }
const MIN = 60_000, TTL = 10 * MIN, TRIES = 5;
const key = (s) => crypto.createHmac('sha256', process.env.IP_SECRET || 'flw-recovery').update(s).digest('hex');
const WRONG = 'Código errado ou fora do prazo.';

// Fixed-window counter: at most `max` per `windowMs`, and at least `gapMs` between two.
export async function throttle(pool, id, { max, windowMs, gapMs = 0 }, now = Date.now()) {
  await pool.query('INSERT IGNORE INTO throttles (id, n, start_ms, last_ms) VALUES (?, 0, ?, 0)', [id, now]);
  const c = await pool.getConnection();
  try {
    await c.beginTransaction();
    const [[r]] = await c.query('SELECT n, start_ms, last_ms FROM throttles WHERE id=? FOR UPDATE', [id]);
    const fresh = !r || now - Number(r.start_ms) >= windowMs; const n = fresh ? 0 : r.n; const start = fresh ? now : Number(r.start_ms); const last = r ? Number(r.last_ms) : 0;
    const wait = n >= max ? start + windowMs - now : last + gapMs - now;
    if (wait > 0) { await c.rollback(); return wait; }
    await c.query('UPDATE throttles SET n=?, start_ms=?, last_ms=? WHERE id=?', [n + 1, start, now, id]); await c.commit(); return 0;
  } catch (e) { await c.rollback().catch(() => {}); throw e; } finally { c.release(); }
}

export function createRecovery(pool, { auth, mailer, sms, now = Date.now }) {
  const one = async (sql, a) => (await pool.query(sql, a))[0][0];
  const clean = (e) => String(e || '').trim().toLowerCase().slice(0, 200);
  const find = (email) => one("SELECT id, name, email, phone FROM users WHERE email=? AND status='active'", [email]);
  const channels = () => ({ email: mailer.configured, sms: sms.configured });
  return {
    channels,
    async start({ email, channel }, ipHash) {
      email = clean(email); channel = channel === 'sms' ? 'sms' : 'email';
      if (!email) throw new RecoveryError('Escreve o teu email.');
      if (!channels()[channel]) throw new RecoveryError(channel === 'sms' ? 'A recuperação por SMS ainda não está disponível.' : 'A recuperação por email ainda não está disponível. Contacta-nos.', 503);
      const t = now();
      if (await throttle(pool, key(`ip:${ipHash}`), { max: 30, windowMs: 60 * MIN }, t)) throw new RecoveryError('Demasiados pedidos. Tenta de novo mais tarde.', 429);
      const wait = await throttle(pool, key(`mail:${email}`), { max: 5, windowMs: 1440 * MIN, gapMs: MIN }, t);
      if (wait) throw new RecoveryError(wait <= MIN ? `Espera ${Math.ceil(wait / 1000)} segundos para pedir outro código.` : 'Já pediste demasiados códigos. Tenta de novo amanhã.', 429);
      // In the background, so the time taken doesn't reveal whether the account exists.
      setImmediate(() => this.deliver(email, channel).catch((e) => console.error('[recuperação]', e.message)));
      return { minutes: TTL / MIN };
    },
    async deliver(email, channel) {
      const u = await find(email); if (!u || (channel === 'sms' && !u.phone)) return false;
      const code = String(crypto.randomInt(0, 1_000_000)).padStart(6, '0'); const id = crypto.randomUUID().replace(/-/g, '');
      await pool.query('DELETE FROM password_resets WHERE user_id=?', [u.id]); // older codes stop working
      await pool.query('INSERT INTO password_resets (id, user_id, code_hash, expires_ms) VALUES (?,?,?,?)', [id, u.id, key(`code:${id}:${code}`), now() + TTL]);
      if (channel === 'sms') await sms.send(u.phone, `FLW Downloader: o teu código é ${code}. Vale 10 minutos. Não o partilhes.`);
      else await mailer.send(u.email, 'password_code', { name: u.name, code, minutes: TTL / MIN });
      return true;
    },
    async verify({ email, code }, ipHash) {
      if (await throttle(pool, key(`verify:${ipHash}`), { max: 60, windowMs: 60 * MIN }, now())) throw new RecoveryError('Demasiados pedidos. Tenta de novo mais tarde.', 429);
      const u = await find(clean(email)); code = String(code || '').replace(/\D/g, '');
      const r = u && await one('SELECT id, code_hash FROM password_resets WHERE user_id=?', [u.id]);
      if (!r || code.length !== 6) throw new RecoveryError(WRONG);
      // Count the guess before checking it, so parallel guesses can't exceed the limit.
      const [c] = await pool.query('UPDATE password_resets SET attempts=attempts+1 WHERE id=? AND attempts<? AND token_hash IS NULL AND expires_ms>?', [r.id, TRIES, now()]);
      if (!c.affectedRows || !crypto.timingSafeEqual(Buffer.from(r.code_hash, 'hex'), Buffer.from(key(`code:${r.id}:${code}`), 'hex'))) throw new RecoveryError(WRONG);
      const token = crypto.randomBytes(32).toString('base64url');
      const [k] = await pool.query('UPDATE password_resets SET token_hash=?, expires_ms=? WHERE id=? AND token_hash IS NULL', [key(`token:${token}`), now() + TTL, r.id]);
      if (!k.affectedRows) throw new RecoveryError(WRONG);
      return { token };
    },
    async reset({ token, password }) {
      password = String(password || '');
      if (password.length < 8 || password.length > 200) throw new RecoveryError('A palavra-passe precisa de pelo menos 8 caracteres.');
      const h = key(`token:${String(token || '')}`);
      const u = await one("SELECT u.id, u.name, u.email FROM password_resets r JOIN users u ON u.id=r.user_id WHERE r.token_hash=? AND r.expires_ms>? AND u.status='active'", [h, now()]);
      const [c] = u ? await pool.query('DELETE FROM password_resets WHERE token_hash=?', [h]) : [{ affectedRows: 0 }]; // single use
      if (!c.affectedRows) throw new RecoveryError('O pedido expirou. Pede um novo código.');
      await auth.setNewPassword(u.id, u.email, password); // ends every session and clears a login lock
      mailer.send(u.email, 'password_changed', { name: u.name, at: now() }).catch(() => {});
      return { ok: true };
    },
  };
}
