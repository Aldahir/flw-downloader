// Contact page: messages, complaints and refund requests. Each gets a number, an email to the person, one to the
// team, and an answer by email from #/admin.
import crypto from 'node:crypto';
import { throttle } from './password-recovery.js';

export class TicketError extends Error { constructor(message, status = 400) { super(message); this.status = status; } }
export const KINDS = { contact: 'Contacto', complaint: 'Reclamação', refund: 'Reclamação com devolução' };
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
const ACK = { contact: 'contact_received', complaint: 'complaint_received', refund: 'refund_received' };
const key = (s) => crypto.createHmac('sha256', process.env.IP_SECRET || 'flw-tickets').update(s).digest('hex');
const HOUR = 3_600_000;
const line = (s, n) => String(s || '').replace(/\s+/g, ' ').trim().slice(0, n);

export function createTickets(pool, mailer, { now = Date.now } = {}) {
  const one = async (sql, a) => (await pool.query(sql, a))[0][0];
  return {
    async create(b, user, ipHash) {
      if (b.website) return { id: '00000000' }; // hidden field: only bots fill it in
      const kind = Object.hasOwn(KINDS, b.kind) ? b.kind : null;
      const name = line(user?.name || b.name, 60), email = line(user?.email || b.email, 200).toLowerCase(), subject = line(b.subject, 120), message = String(b.message || '').replace(/\r/g, '').trim();
      if (!kind) throw new TicketError('Escolhe o tipo de mensagem.');
      if (kind === 'refund' && !user) throw new TicketError('Entra na tua conta para pedir uma devolução.', 401);
      if (!name) throw new TicketError('Escreve o teu nome.');
      if (!EMAIL_RE.test(email)) throw new TicketError('Esse email não parece válido.');
      if (!subject) throw new TicketError('Escreve o assunto.');
      if (message.length < 10 || message.length > 4000) throw new TicketError('A mensagem deve ter entre 10 e 4000 caracteres.');
      let reference = null;
      if (kind === 'refund') {
        reference = line(b.reference, 20).toUpperCase();
        if (!await one('SELECT 1 ok FROM payment_requests WHERE user_id=? AND reference=?', [user.id, reference])) throw new TicketError('Escolhe o pagamento a que se refere a devolução.');
      }
      if (await throttle(pool, key(`ip:${ipHash}`), { max: 5, windowMs: HOUR }, now()) || await throttle(pool, key(`to:${email}`), { max: 5, windowMs: 24 * HOUR }, now())) throw new TicketError('Já enviaste várias mensagens. Tenta de novo mais tarde.', 429);
      const id = crypto.randomBytes(4).toString('hex').toUpperCase();
      await pool.query('INSERT INTO tickets (id, user_id, kind, name, email, subject, message, payment_reference) VALUES (?,?,?,?,?,?,?,?)', [id, user?.id || null, kind, name, email, subject, message, reference]);
      // The message itself is not repeated to the sender: the form can't be used to write to other people.
      mailer.send(email, ACK[kind], { name: user ? name : '', id, reference, at: now() }).catch(() => {});
      mailer.admins('admin_ticket', { id, kindLabel: KINDS[kind], name, email, subject, message, reference }).catch(() => {});
      return { id, mail: mailer.configured };
    },
    async open() {
      return (await pool.query("SELECT id, kind, name, email, subject, message, payment_reference, created_at FROM tickets WHERE status='open' ORDER BY created_at LIMIT 200"))[0].map((t) => ({ id: t.id, kind: t.kind, kindLabel: KINDS[t.kind], name: t.name, email: t.email, subject: t.subject, message: t.message, reference: t.payment_reference, createdAt: new Date(t.created_at).getTime() }));
    },
    async reply(id, text) {
      const reply = String(text || '').replace(/\r/g, '').trim();
      if (reply.length < 2 || reply.length > 4000) throw new TicketError('Escreve a resposta (até 4000 caracteres).');
      if (!mailer.configured) throw new TicketError('Configura primeiro o envio de emails (SMTP_URL no .env).', 409);
      const t = await one('SELECT id, kind, name, email FROM tickets WHERE id=?', [String(id).slice(0, 8)]);
      const [r] = t ? await pool.query("UPDATE tickets SET status='closed', reply=?, closed_at=NOW(3) WHERE id=? AND status='open'", [reply, t.id]) : [{ affectedRows: 0 }];
      if (!r.affectedRows) throw new TicketError('Mensagem não encontrada ou já respondida.', 404);
      return mailer.send(t.email, 'ticket_reply', { name: t.name, id: t.id, kind: t.kind, reply });
    },
  };
}
