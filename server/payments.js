// Manual payment requests: upgrading to Pro or buying extra storage happens by bank transfer or
// Multicaixa Express, not a payment gateway (none is wired in for Kz yet). The user picks what they
// want, gets a reference and the account's payment details, uploads a proof, and someone in
// ADMIN_EMAILS (see server/auth.js) approves or rejects it from #/admin.
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { PLANS, STORAGE_ADDONS } from './plans.js';
import { cache } from './cache.js';

export class PaymentError extends Error { constructor(message, status = 400) { super(message); this.status = status; } }
export const MAX_PROOF = 8 * 1024 * 1024;
const PROOF_EXT = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp', 'application/pdf': 'pdf' };
const MAX_PENDING = 3; // per account, so one person can't flood the review queue

function itemFor(kind, itemId) {
  if (kind === 'plan') { const p = PLANS[itemId]; return p && itemId !== 'free' ? { label: p.label, price: p.price } : null; }
  if (kind === 'storage_addon') { const a = STORAGE_ADDONS.find((x) => x.id === itemId); return a ? { label: a.label, price: a.price } : null; }
  return null;
}
const pubRow = (r) => ({ id: r.id, userId: r.user_id, kind: r.kind, itemId: r.item_id, amountKz: r.amount_kz, reference: r.reference,
  proofUrl: r.proof_url, status: r.status, note: r.note, createdAt: new Date(r.created_at).getTime(), reviewedAt: r.reviewed_at ? new Date(r.reviewed_at).getTime() : null });

export function createPayments(pool, proofDir) {
  fs.mkdirSync(proofDir, { recursive: true });
  const one = async (sql, args) => (await pool.query(sql, args))[0][0];
  const reference = () => crypto.randomBytes(5).toString('hex').toUpperCase();

  return {
    catalogue: () => ({
      plans: Object.entries(PLANS).filter(([id]) => id !== 'free').map(([id, p]) => ({ id, label: p.label, price: p.price, benefits: p.benefits })),
      addons: STORAGE_ADDONS,
      free: { id: 'free', label: PLANS.free.label, price: 0, benefits: PLANS.free.benefits },
      // Where to pay: Multicaixa "pagamento por referência" (entity + reference), bank transfer (IBAN), and
      // optionally a Multicaixa Express phone number. All from .env; empty ones are not shown.
      instructions: { entity: process.env.PAYMENT_ENTITY || '', reference: process.env.PAYMENT_REFERENCE || '', bankName: process.env.PAYMENT_BANK_NAME || '', iban: process.env.PAYMENT_IBAN || '', multicaixa: process.env.PAYMENT_MULTICAIXA || '' },
    }),

    async create(userId, { kind, itemId }) {
      const item = itemFor(kind, itemId);
      if (!item) throw new PaymentError('Escolhe um plano ou pacote de armazenamento válido.');
      if (kind === 'storage_addon') {
        const cur = await one("SELECT (plan<>'free' AND renews_at IS NOT NULL AND renews_at <= NOW(3)) ended FROM subscriptions WHERE user_id=? ORDER BY id DESC LIMIT 1", [userId]);
        if (cur?.ended) throw new PaymentError('O teu plano terminou. Renova-o antes de comprar mais armazenamento.', 409);
      }
      if ((await one("SELECT COUNT(*) n FROM payment_requests WHERE user_id=? AND status='pending'", [userId])).n >= MAX_PENDING)
        throw new PaymentError(`Já tens ${MAX_PENDING} pedidos por aprovar. Espera que sejam revistos, ou cancela um.`);
      const id = crypto.randomUUID().replace(/-/g, '').slice(0, 12); const ref = reference();
      await pool.query('INSERT INTO payment_requests (id, user_id, kind, item_id, amount_kz, reference) VALUES (?,?,?,?,?,?)', [id, userId, kind, itemId, item.price, ref]);
      return { id, reference: ref, amountKz: item.price, label: item.label };
    },

    async proof(userId, id, buf, mime) {
      const ext = PROOF_EXT[mime];
      if (!Buffer.isBuffer(buf) || !buf.length || !ext) throw new PaymentError('Envia uma imagem (JPG, PNG ou WebP) ou um PDF do comprovativo.');
      if (buf.length > MAX_PROOF) throw new PaymentError('O ficheiro tem mais de 8 MB.');
      const row = await one("SELECT id, proof_url FROM payment_requests WHERE id=? AND user_id=? AND status='pending'", [id, userId]);
      if (!row) throw new PaymentError('Pedido não encontrado ou já foi revisto.', 404);
      const file = `${id}.${ext}`;
      fs.writeFileSync(path.join(proofDir, file), buf);
      await pool.query('UPDATE payment_requests SET proof_url=? WHERE id=?', [`/uploads/payment-proofs/${file}`, id]);
      return { ok: true, replaced: !!row.proof_url };
    },

    async mine(userId) {
      const [rows] = await pool.query('SELECT id, user_id, kind, item_id, amount_kz, reference, proof_url, status, note, created_at, reviewed_at FROM payment_requests WHERE user_id=? ORDER BY created_at DESC', [userId]);
      return rows.map(pubRow);
    },

    async cancel(userId, id) {
      const [r] = await pool.query("UPDATE payment_requests SET status='cancelled', reviewed_at=NOW(3) WHERE id=? AND user_id=? AND status='pending'", [id, userId]); // kept on record
      if (!r.affectedRows) throw new PaymentError('Pedido não encontrado ou já foi revisto.', 404);
      return this.describe(id);
    },
    // What the emails about a request need.
    async describe(id) { const r = await one('SELECT kind, item_id, amount_kz, reference FROM payment_requests WHERE id=?', [id]); return r && { label: itemFor(r.kind, r.item_id)?.label || r.item_id, amountKz: r.amount_kz, reference: r.reference }; },

    // ---- reviewed by an admin ----
    async pending() {
      const [rows] = await pool.query("SELECT p.id, p.user_id, p.kind, p.item_id, p.amount_kz, p.reference, p.proof_url, p.status, p.note, p.created_at, p.reviewed_at, u.name user_name, u.email user_email FROM payment_requests p JOIN users u ON u.id = p.user_id WHERE p.status='pending' ORDER BY p.created_at LIMIT 200");
      return rows.map((r) => ({ ...pubRow(r), userName: r.user_name, userEmail: r.user_email }));
    },

    async approve(id) {
      const c = await pool.getConnection(); let row, cur;
      try {
        await c.beginTransaction(); // locked, so approving twice at the same time can't give the plan twice
        [[row]] = await c.query('SELECT id, user_id, kind, item_id, amount_kz, reference, status FROM payment_requests WHERE id=? FOR UPDATE', [id]);
        if (!row || row.status !== 'pending') throw new PaymentError('Pedido não encontrado ou já foi revisto.', 404);
        await c.query('SELECT id FROM users WHERE id=? FOR UPDATE', [row.user_id]); // one approval at a time per account
        [[cur]] = await c.query('SELECT id, plan, storage_addon_mb, (plan<>\'free\' AND renews_at IS NOT NULL AND renews_at <= NOW(3)) ended FROM subscriptions WHERE user_id=? ORDER BY id DESC LIMIT 1', [row.user_id]);
        if (row.kind === 'plan') {
          // Renewing the same plan adds 30 days to what is left; another plan starts now. Extra storage ends with an ended plan.
          const same = cur && !cur.ended && cur.plan === row.item_id;
          await c.query(`INSERT INTO subscriptions (user_id, plan, status, renews_at, storage_addon_mb) SELECT ?, ?, 'active', DATE_ADD(GREATEST(NOW(3), COALESCE((SELECT x.renews_at FROM (SELECT renews_at FROM subscriptions WHERE id=?) x), NOW(3))), INTERVAL 30 DAY), ?`, [row.user_id, row.item_id, same ? cur.id : 0, cur && !cur.ended ? cur.storage_addon_mb || 0 : 0]);
        } else {
          if (cur?.ended) throw new PaymentError('O plano desta conta terminou. Aprova primeiro a renovação do plano.', 409);
          const addon = STORAGE_ADDONS.find((x) => x.id === row.item_id);
          await c.query('UPDATE subscriptions SET storage_addon_mb=storage_addon_mb+? WHERE id=?', [addon?.mb || 0, cur.id]);
        }
        await c.query("UPDATE payment_requests SET status='approved', reviewed_at=NOW(3) WHERE id=?", [id]);
        await c.commit();
      } catch (e) { await c.rollback().catch(() => {}); throw e; } finally { c.release(); }
      await cache.del(`sub:${row.user_id}`); // the new plan applies right away
      const item = itemFor(row.kind, row.item_id);
      return { userId: row.user_id, ...(await one('SELECT email userEmail, name FROM users WHERE id=?', [row.user_id])), label: item?.label || row.item_id, amountKz: row.amount_kz, reference: row.reference,
        ...(row.kind === 'plan' ? { previous: cur && !cur.ended && cur.plan !== 'free' && cur.plan !== row.item_id ? PLANS[cur.plan]?.label : '', endsAt: new Date((await one('SELECT renews_at FROM subscriptions WHERE user_id=? ORDER BY id DESC LIMIT 1', [row.user_id])).renews_at).getTime() } : {}) };
    },

    async reject(id, note) {
      const row = await one('SELECT id, user_id, kind, item_id, amount_kz, reference, proof_url, status, note, created_at, reviewed_at FROM payment_requests WHERE id=?', [id]);
      if (!row || row.status !== 'pending') throw new PaymentError('Pedido não encontrado ou já foi revisto.', 404);
      await pool.query("UPDATE payment_requests SET status='rejected', note=?, reviewed_at=NOW(3) WHERE id=?", [String(note || '').slice(0, 255), id]);
      const item = itemFor(row.kind, row.item_id);
      return { userId: row.user_id, ...(await one('SELECT email userEmail, name FROM users WHERE id=?', [row.user_id])), label: item?.label || row.item_id, amountKz: row.amount_kz, reference: row.reference, note };
    },
  };
}
