// Announcements sent by the team from #/admin, and greetings sent automatically.
//   policy_updated        every active account (about the service itself)
//   payment_data_changed  accounts with a payment still to be confirmed
//   new_plans             newsletter subscribers only
// Greetings: birthday to whoever gave day and month; Christmas and New Year to whoever asked for them.
import { planLines } from './email-templates.js';

export class CampaignError extends Error { constructor(message, status = 400) { super(message); this.status = status; } }
const text = (s, n) => String(s || '').replace(/\r/g, '').trim().slice(0, n);

export function createCampaigns(pool, mailer) {
  const many = async (sql, a = []) => (await pool.query(sql, a))[0];
  const AUDIENCE = {
    policy_updated: async (b) => {
      const docs = [b.privacy && 'Política de privacidade', b.terms && 'Termos de uso'].filter(Boolean).join(' e '); const summary = text(b.summary, 2000), date = text(b.date, 60);
      if (!docs) throw new CampaignError('Escolhe o documento alterado.'); if (!summary) throw new CampaignError('Resume o que mudou.'); if (!date) throw new CampaignError('Indica a data em que entra em vigor.');
      return (await many("SELECT name, email FROM users WHERE status='active'")).map((u) => ({ to: u.email, data: { name: u.name, docs, summary, date } }));
    },
    payment_data_changed: async () => (await many("SELECT u.name, u.email, GROUP_CONCAT(p.reference SEPARATOR ', ') refs FROM payment_requests p JOIN users u ON u.id=p.user_id WHERE p.status='pending' AND u.status='active' GROUP BY u.id")).map((u) => ({ to: u.email, data: { name: u.name, references: u.refs } })),
    new_plans: async (b) => (await many('SELECT email, token FROM newsletter_subscribers WHERE unsubscribed_at IS NULL AND token IS NOT NULL')).map((s) => ({ to: s.email, data: { summary: text(b.summary, 2000), plans: planLines(), token: s.token } })),
  };
  return {
    async send(template, body = {}, { dryRun = false } = {}) {
      if (!Object.hasOwn(AUDIENCE, template)) throw new CampaignError('Anúncio desconhecido.', 404);
      const list = await AUDIENCE[template](body);
      if (dryRun) return { recipients: list.length };
      if (!mailer.configured) throw new CampaignError('Configura primeiro o envio de emails (SMTP_URL no .env).', 409);
      if (!list.length) throw new CampaignError('Não há ninguém para receber este anúncio.');
      const c = await pool.getConnection();
      try { // one at a time, and never the same one twice in ten minutes
        const [[{ ok }]] = await c.query("SELECT GET_LOCK('flw_campaign', 5) ok"); if (!ok) throw new CampaignError('Há outro envio a decorrer.', 409);
        try {
          if ((await c.query('SELECT 1 FROM campaigns WHERE template=? AND created_at > NOW(3) - INTERVAL 10 MINUTE LIMIT 1', [template]))[0].length) throw new CampaignError('Este anúncio acabou de ser enviado. Espera 10 minutos.', 409);
          await c.query('INSERT INTO campaigns (template, recipients) VALUES (?,?)', [template, list.length]); await mailer.enqueue(list, template);
        } finally { await c.query("SELECT RELEASE_LOCK('flw_campaign')"); }
      } finally { c.release(); }
      mailer.flush().catch((e) => console.error(e.message));
      return { recipients: list.length };
    },
    // Called every ten minutes; sends from 8 in the morning in Luanda, once a year each.
    async greetings(now = Date.now()) {
      if (!mailer.configured) return 0;
      const d = new Date(now + 3_600_000); if (d.getUTCHours() < 8) return 0;
      const year = d.getUTCFullYear(), day = d.toISOString().slice(5, 10); const leap = new Date(Date.UTC(year, 1, 29)).getUTCMonth() === 1;
      const jobs = [['birthday', 's.birthday=?' + (day === '02-28' && !leap ? " OR s.birthday='02-29'" : ''), [day]]];
      if (day === '12-25') jobs.push(['christmas', 's.greetings=1', []]);
      if (day === '01-01') jobs.push(['new_year', 's.greetings=1', []]);
      let n = 0;
      for (const [kind, where, args] of jobs) {
        const list = [];
        for (const u of await many(`SELECT u.id, u.name, u.email FROM users u JOIN user_settings s ON s.user_id=u.id WHERE u.status='active' AND (${where})`, args)) {
          const [r] = await pool.query('INSERT IGNORE INTO greetings_sent (user_id, kind, year) VALUES (?,?,?)', [u.id, kind, year]);
          if (r.affectedRows) list.push({ to: u.email, data: { name: u.name, year } });
        }
        if (list.length) await mailer.enqueue(list, kind); n += list.length;
      }
      if (n) mailer.flush().catch((e) => console.error(e.message));
      return n;
    },
  };
}
