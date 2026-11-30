// One place every email in the app goes through (templates: email-templates.js). Every message is logged in
// `mail_log`, and really sent only when SMTP_URL is set. A message that fails is retried (flush), up to MAX_TRIES.
import nodemailer from 'nodemailer';
import { renderEmail } from './email-templates.js';

const FROM = process.env.MAIL_FROM || 'FLW Downloader <no-reply@flw.local>';
const MAX_TRIES = 6;
const NO_RETRY = new Set(['password_code', 'account_activation']); // a late code is useless, and it must not be stored
const ONCE = new Set(['account_deleted']); // nothing about the address is kept after these are sent

export function createMailer(pool, { smtpUrl = process.env.SMTP_URL } = {}) {
  // Time limits so a slow mail server never holds up a request.
  const transport = smtpUrl ? nodemailer.createTransport(smtpUrl, { connectionTimeout: 10_000, greetingTimeout: 10_000, socketTimeout: 20_000 }) : null;

  let flushing = false;
  async function deliver(to, template, data) {
    const m = renderEmail(template, data);
    if (!transport) return false;
    try { await transport.sendMail({ from: FROM, to, subject: m.subject, html: m.html, text: m.text, headers: m.headers }); return true; }
    catch (e) { console.error(`[mailer] falhou o envio (${template}):`, e.message); return false; }
  }
  return {
    configured: !!transport,
    async send(to, template, data = {}) {
      const { subject } = renderEmail(template, data);
      const sent = await deliver(to, template, data);
      if (sent && ONCE.has(template)) return { sent };
      const retry = transport && !sent && !NO_RETRY.has(template);
      await pool.query('INSERT INTO mail_log (to_email, template, subject, sent, data, attempts, retry) VALUES (?,?,?,?,?,?,?)', [to, template, subject, sent ? 1 : 0, retry ? JSON.stringify(data) : null, transport ? 1 : 0, retry ? 1 : 0]).catch((e) => console.error('[mailer] registo falhou:', e.message));
      return { sent };
    },
    // To everyone in ADMIN_EMAILS.
    async admins(template, data) { for (const to of String(process.env.ADMIN_EMAILS || '').split(',').map((e) => e.trim()).filter(Boolean)) await this.send(to, template, data); },
    // Leave many emails to be sent in the background (announcements, greetings).
    async enqueue(list, template) {
      for (let i = 0; i < list.length; i += 200) await pool.query('INSERT INTO mail_log (to_email, template, subject, sent, data, attempts, retry) VALUES ?', [list.slice(i, i + 200).map(({ to, data }) => [to, template, renderEmail(template, data).subject, 0, JSON.stringify(data), 0, 1])]);
    },
    // Send what is waiting or failed before. One run at a time.
    async flush() {
      if (!transport || flushing) return 0;
      flushing = true; try { return await this.flushNow(); } finally { flushing = false; }
    },
    async flushNow() {
      const [rows] = await pool.query('SELECT id, to_email, template, data, attempts FROM mail_log WHERE retry=1 ORDER BY attempts, id LIMIT 300');
      let n = 0;
      for (const r of rows) {
        const ok = await deliver(r.to_email, r.template, typeof r.data === 'string' ? JSON.parse(r.data) : r.data || {}).catch(() => false);
        if (ok) { n++; if (ONCE.has(r.template)) await pool.query('DELETE FROM mail_log WHERE id=?', [r.id]); else await pool.query('UPDATE mail_log SET sent=1, retry=0, data=NULL, attempts=attempts+1 WHERE id=?', [r.id]); }
        else await pool.query('UPDATE mail_log SET attempts=attempts+1, retry=? WHERE id=?', [r.attempts + 1 < MAX_TRIES ? 1 : 0, r.id]);
      }
      return n;
    },
    async failing() { return (await pool.query('SELECT id, to_email, template, attempts, created_at FROM mail_log WHERE sent=0 AND attempts>0 ORDER BY id DESC LIMIT 50'))[0]; },
  };
}
