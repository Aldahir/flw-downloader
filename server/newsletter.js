// Newsletter subscriptions. Each has a random token, used in the cancel link of the emails.
import crypto from 'node:crypto';

export function createNewsletter(pool, mailer) {
  const one = async (sql, a) => (await pool.query(sql, a))[0][0];
  const mail = (...a) => mailer.send(...a).catch((e) => console.error('[mailer]', e.message));
  return {
    async isSubscribed(email) { return !!(await one('SELECT 1 ok FROM newsletter_subscribers WHERE email=? AND unsubscribed_at IS NULL', [email])); },
    async subscribe(email, userId = null) {
      if (await this.isSubscribed(email)) return; // no second confirmation
      await pool.query('INSERT INTO newsletter_subscribers (email, user_id, token) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE unsubscribed_at=NULL, token=VALUES(token), user_id=COALESCE(VALUES(user_id), user_id)', [email, userId, crypto.randomBytes(16).toString('hex')]);
      const { token } = await one('SELECT token FROM newsletter_subscribers WHERE email=?', [email]);
      await mail(email, 'newsletter_confirm', { token });
    },
    async cancel(email) {
      const [r] = await pool.query('UPDATE newsletter_subscribers SET unsubscribed_at=NOW(3) WHERE email=? AND unsubscribed_at IS NULL', [email]);
      if (r.affectedRows) await mail(email, 'newsletter_cancelled', {});
    },
    async validToken(t) { return /^[0-9a-f]{32}$/.test(t) && !!(await one('SELECT 1 ok FROM newsletter_subscribers WHERE token=? AND unsubscribed_at IS NULL', [t])); },
    async cancelByToken(t) { const r = /^[0-9a-f]{32}$/.test(t) && await one('SELECT email FROM newsletter_subscribers WHERE token=?', [t]); if (r) await this.cancel(r.email); },
  };
}
