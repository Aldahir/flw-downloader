// Requests about a whole account.
//   deletion: the account is deactivated at once; the team reviews it (#/admin) and completes it. Completing
//             removes the personal data but keeps payments (with proofs) and anonymous totals for reports.
//   export:   collected in the background into a ZIP, announced by email, downloadable for 7 days after signing in.
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { cache } from './cache.js';

const JSZip = createRequire(import.meta.url)('jszip');
export class RequestError extends Error { constructor(message, status = 400) { super(message); this.status = status; } }
const EXPORT_DAYS = 7;
const newId = () => crypto.randomUUID().replace(/-/g, '').slice(0, 12);

export function createAccountRequests(pool, { auth, mailer, avatars, removeOwned, uploads }) {
  const dir = path.join(uploads, 'exports'); fs.mkdirSync(dir, { recursive: true });
  const one = async (sql, a, c = pool) => (await c.query(sql, a))[0][0];
  const many = async (sql, a) => (await pool.query(sql, a))[0];
  const zipPath = (id) => path.join(dir, `${id}.zip`);
  const proofFile = (url) => (url ? path.join(uploads, 'payment-proofs', path.basename(url)) : null);
  const mail = (...a) => mailer.send(...a).catch((e) => console.error('[mailer]', e.message));

  async function collect(id) {
    const u = await one('SELECT id, name, email, avatar_url, phone, gender, birth_year, location, created_at, updated_at FROM users WHERE id=?', [id]);
    if (!u) throw new RequestError('Conta não encontrada.', 404);
    const q = (sql) => many(sql, [id]);
    const [settings, subscriptions, sessions, logins, apiKeys, qrCodes, qrScans, payments, history, usage, newsletter, emails, messages] = await Promise.all([
      auth.settings(id), q('SELECT plan, status, started_at, renews_at, canceled_at, storage_addon_mb FROM subscriptions WHERE user_id=? ORDER BY id'),
      q('SELECT created_at, last_seen, expires_at, device, os, browser, country, city FROM sessions WHERE user_id=?'),
      q('SELECT ok, at, email, device, os, browser, country, city FROM login_events WHERE user_id=? ORDER BY id DESC'),
      q('SELECT id, name, prefix, created_at, last_used FROM api_keys WHERE user_id=?'),
      q('SELECT id, code, title, type, target, active, design, created_at FROM qr_codes WHERE user_id=?'),
      q('SELECT s.qr_id, s.at, s.device, s.os, s.browser, s.country, s.region, s.city, s.referrer FROM qr_scans s JOIN qr_codes c ON c.id=s.qr_id WHERE c.user_id=?'),
      q('SELECT id, kind, item_id, amount_kz, reference, proof_url, status, note, created_at, reviewed_at FROM payment_requests WHERE user_id=? ORDER BY created_at'),
      q('SELECT id, kind, title, url, platform, status, size_bytes, created_at, finished_at FROM jobs WHERE user_id=? ORDER BY created_at'),
      many('SELECT day, downloads, hq FROM download_usage WHERE subject=?', [`u:${id}`]),
      many('SELECT email, created_at, unsubscribed_at FROM newsletter_subscribers WHERE email=?', [u.email]),
      many('SELECT template, subject, sent, created_at FROM mail_log WHERE to_email=? ORDER BY id', [u.email]),
      many('SELECT id, kind, subject, message, payment_reference, status, reply, created_at, closed_at FROM tickets WHERE user_id=? OR email=? ORDER BY created_at', [id, u.email])]);
    const zip = new JSZip();
    zip.file('dados.json', JSON.stringify({ exportedAt: new Date().toISOString(), profile: u, settings, subscriptions, sessions, logins, apiKeys, qrCodes, qrScans, payments, history, downloadUsage: usage, newsletter, emails, messages }, null, 2));
    zip.file('LEIA-ME.txt', 'Dados que o FLW Downloader guarda sobre a tua conta.\r\n\r\ndados.json: perfil, definições, subscrições, sessões, histórico, pagamentos, códigos QR, newsletter e emails enviados.\r\ncomprovativos/: os comprovativos de pagamento que enviaste.\r\n\r\nAs palavras-passe e as chaves de API só existem cifradas (hash) e não são exportadas. Os vídeos descarregados estão no teu histórico enquanto o plano os mantiver.\r\n');
    for (const p of payments) { const f = proofFile(p.proof_url); if (f && fs.existsSync(f)) zip.file(`comprovativos/${p.reference}${path.extname(f)}`, fs.readFileSync(f)); }
    if (u.avatar_url) { const f = path.join(uploads, 'avatars', path.basename(u.avatar_url.split('?')[0])); if (fs.existsSync(f)) zip.file(`foto${path.extname(f)}`, fs.readFileSync(f)); }
    return { user: u, buf: await zip.generateAsync({ type: 'nodebuffer', compression: 'DEFLATE' }) };
  }

  let working = false;
  async function processExports() {
    if (working) return; working = true;
    try {
      for (const r of await many("SELECT r.id, r.user_id, u.email, u.name FROM account_requests r JOIN users u ON u.id=r.user_id WHERE r.kind='export' AND r.status='pending' AND u.status='active' ORDER BY r.created_at", [])) {
        try {
          const { buf } = await collect(r.user_id); fs.writeFileSync(zipPath(r.id), buf);
          const expiresAt = new Date(Date.now() + EXPORT_DAYS * 86_400_000);
          await pool.query("UPDATE account_requests SET status='done', done_at=NOW(3), expires_at=? WHERE id=?", [expiresAt, r.id]);
          await mail(r.email, 'export_ready', { name: r.name, expiresAt: expiresAt.getTime() });
        } catch (e) {
          console.error('Recolha de dados falhou:', e); fs.rmSync(zipPath(r.id), { force: true });
          await pool.query("UPDATE account_requests SET status='failed', done_at=NOW(3) WHERE id=?", [r.id]);
          await mail(r.email, 'export_failed', { name: r.name });
        }
      }
    } finally { working = false; }
  }

  return {
    processExports,
    async requestExport(user) {
      if (await one("SELECT id FROM account_requests WHERE user_id=? AND kind='export' AND (status='pending' OR (status='done' AND created_at > NOW(3) - INTERVAL 1 DAY)) LIMIT 1", [user.id])) throw new RequestError('Já tens um pedido recente. Só podes pedir os dados uma vez por dia.', 429);
      const id = newId(); await pool.query("INSERT INTO account_requests (id, user_id, kind) VALUES (?, ?, 'export')", [id, user.id]);
      await mail(user.email, 'export_received', { name: user.name, id, at: Date.now() });
      return { id, status: 'pending' };
    },
    async latestExport(userId) {
      const r = await one("SELECT id, status, created_at, expires_at FROM account_requests WHERE user_id=? AND kind='export' ORDER BY created_at DESC LIMIT 1", [userId]);
      if (!r) return null;
      const ready = r.status === 'done' && new Date(r.expires_at) > new Date() && fs.existsSync(zipPath(r.id));
      return { id: r.id, status: r.status === 'done' && !ready ? 'expired' : r.status, createdAt: new Date(r.created_at).getTime(), expiresAt: r.expires_at ? new Date(r.expires_at).getTime() : null };
    },
    async exportFile(userId, id) {
      if (!/^[0-9a-f]{12}$/.test(id)) return null;
      const r = await one("SELECT id FROM account_requests WHERE id=? AND user_id=? AND kind='export' AND status='done' AND expires_at > NOW(3)", [id, userId]);
      return r && fs.existsSync(zipPath(id)) ? zipPath(id) : null;
    },
    async sweep() {
      for (const r of await many("SELECT id FROM account_requests WHERE kind='export' AND expires_at < NOW(3)", [])) fs.rmSync(zipPath(r.id), { force: true });
    },

    // Deactivate now; the team completes it later.
    async requestDeletion(user, password) {
      await auth.checkPassword(user.id, password);
      const id = newId(); const c = await pool.getConnection();
      try {
        await c.beginTransaction();
        const [r] = await c.query("UPDATE users SET status='deactivated', deactivated_at=NOW(3) WHERE id=? AND status='active'", [user.id]);
        if (!r.affectedRows) throw new RequestError('Esta conta já está desativada.', 409);
        await c.query('DELETE FROM sessions WHERE user_id=?', [user.id]);
        await c.query("INSERT INTO account_requests (id, user_id, kind) VALUES (?, ?, 'deletion')", [id, user.id]);
        await c.commit();
      } catch (e) { await c.rollback().catch(() => {}); throw e; } finally { c.release(); }
      await mail(user.email, 'account_deactivated', { name: user.name, id, at: Date.now() });
      mailer.admins('admin_account_request', { email: user.email, id }).catch(() => {});
      return { id };
    },

    // ---- for the team ----
    async pending() {
      return (await many("SELECT r.id, r.created_at, u.name, u.email, (SELECT COUNT(*) FROM payment_requests p WHERE p.user_id=u.id AND p.status='pending') open_payments, (SELECT COUNT(*) FROM payment_requests p WHERE p.user_id=u.id) payments, (SELECT COUNT(*) FROM jobs j WHERE j.user_id=u.id) jobs FROM account_requests r JOIN users u ON u.id=r.user_id WHERE r.kind='deletion' AND r.status='pending' ORDER BY r.created_at LIMIT 200", []))
        .map((r) => ({ id: r.id, createdAt: new Date(r.created_at).getTime(), name: r.name, email: r.email, openPayments: r.open_payments, payments: r.payments, jobs: r.jobs }));
    },
    async reactivate(id) {
      const r = await one("SELECT r.user_id, u.email, u.name FROM account_requests r JOIN users u ON u.id=r.user_id WHERE r.id=? AND r.kind='deletion' AND r.status='pending'", [id]);
      if (!r) throw new RequestError('Pedido não encontrado ou já concluído.', 404);
      await pool.query("UPDATE account_requests SET status='cancelled', done_at=NOW(3) WHERE id=?", [id]);
      await pool.query("UPDATE users SET status='active', deactivated_at=NULL WHERE id=?", [r.user_id]);
      await mail(r.email, 'account_reactivated', { name: r.name });
    },
    async complete(id) {
      // The person must be told by email, and afterwards we no longer have the address.
      if (!mailer.configured) throw new RequestError('Configura primeiro o envio de emails (SMTP_URL no .env): o utilizador tem de receber a confirmação.', 409);
      const c = await pool.getConnection(); let u, exportsOf;
      try {
        await c.beginTransaction();
        u = await one("SELECT u.id, u.email, u.name, u.created_at FROM account_requests r JOIN users u ON u.id=r.user_id WHERE r.id=? AND r.kind='deletion' AND r.status='pending' AND u.status='deactivated' FOR UPDATE", [id], c);
        if (!u) throw new RequestError('Pedido não encontrado ou já concluído.', 404);
        if ((await one("SELECT COUNT(*) n FROM payment_requests WHERE user_id=? AND status='pending'", [u.id], c)).n) throw new RequestError('Esta conta tem pagamentos por confirmar. Aprova-os ou rejeita-os antes de concluir.', 409);
        const [jobs] = await c.query('SELECT platform, status, COUNT(*) n, COALESCE(SUM(size_bytes),0) bytes FROM jobs WHERE user_id=? GROUP BY platform, status', [u.id]);
        const [pays] = await c.query('SELECT status, kind, item_id, COUNT(*) n, SUM(amount_kz) kz FROM payment_requests WHERE user_id=? GROUP BY status, kind, item_id', [u.id]);
        const plan = (await one('SELECT plan FROM subscriptions WHERE user_id=? ORDER BY id DESC LIMIT 1', [u.id], c))?.plan || 'free';
        const qr = (await one('SELECT COUNT(*) n FROM qr_codes WHERE user_id=?', [u.id], c)).n;
        [exportsOf] = await c.query("SELECT id FROM account_requests WHERE user_id=? AND kind='export'", [u.id]);
        const ref = newId();
        await c.query('INSERT INTO deleted_accounts (id, created_month, last_plan, stats) VALUES (?,?,?,?)', [ref, new Date(u.created_at).toISOString().slice(0, 7), plan, JSON.stringify({ jobs: jobs.map((j) => ({ ...j, bytes: Number(j.bytes) })), payments: pays.map((x) => ({ ...x, kz: Number(x.kz) })), qrCodes: qr })]);
        await c.query('UPDATE payment_requests SET former_account=? WHERE user_id=?', [ref, u.id]);
        await c.query('DELETE FROM jobs WHERE user_id=?', [u.id]);
        await c.query('DELETE FROM login_events WHERE user_id=? OR email=?', [u.id, u.email]);
        await c.query('DELETE FROM newsletter_subscribers WHERE email=? OR user_id=?', [u.email, u.id]);
        await c.query('DELETE FROM mail_log WHERE to_email=?', [u.email]);
        await c.query("DELETE FROM tickets WHERE kind='contact' AND (user_id=? OR email=?)", [u.id, u.email]);
        await c.query("UPDATE tickets SET name='', email='', status='closed', closed_at=COALESCE(closed_at, NOW(3)) WHERE user_id=? OR email=?", [u.id, u.email]); // complaints and refunds stay, without the person
        await c.query('DELETE FROM download_usage WHERE subject=?', [`u:${u.id}`]);
        await c.query("UPDATE account_requests SET status='done', done_at=NOW(3) WHERE id=?", [id]);
        await c.query('DELETE FROM users WHERE id=?', [u.id]); // sessions, keys, QR, settings, subscriptions cascade; payments stay
        await c.commit();
      } catch (e) { await c.rollback().catch(() => {}); throw e; } finally { c.release(); }
      await auth.clearLock(u.email).catch(() => {}); await cache.del(`sub:${u.id}`);
      avatars.remove(u.id); removeOwned(u.id);
      for (const x of exportsOf) fs.rmSync(zipPath(x.id), { force: true });
      const { sent } = await mailer.send(u.email, 'account_deleted', { name: u.name, at: Date.now() });
      return { sent };
    },
  };
}
