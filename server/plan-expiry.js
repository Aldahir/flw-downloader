// Plans end on renews_at (nothing renews by itself). The end itself is applied wherever the plan is read
// (auth.subscription); this only tells people: 3 days before, and once it has ended.
import { PLANS } from './plans.js';

const LATEST = 'SELECT s.id, s.plan, s.renews_at, u.email, u.name FROM subscriptions s JOIN users u ON u.id=s.user_id JOIN (SELECT user_id, MAX(id) id FROM subscriptions GROUP BY user_id) l ON l.id=s.id';

export async function notifyPlanEnds(pool, mailer) {
  const run = async (col, where, template) => {
    const [rows] = await pool.query(`${LATEST} WHERE s.plan<>'free' AND u.status='active' AND s.${col} IS NULL AND ${where}`);
    let n = 0;
    for (const r of rows) {
      const [c] = await pool.query(`UPDATE subscriptions SET ${col}=NOW(3) WHERE id=? AND ${col} IS NULL`, [r.id]); // claim it, so it is sent once
      if (!c.affectedRows) continue;
      await mailer.send(r.email, template, { name: r.name, label: PLANS[r.plan]?.label || r.plan, endsAt: new Date(r.renews_at).getTime() }); n++;
    }
    return n;
  };
  return {
    expiring: await run('expiring_mail_at', 's.renews_at > NOW(3) AND s.renews_at <= NOW(3) + INTERVAL 3 DAY', 'plan_expiring'),
    expired: await run('expired_mail_at', 's.renews_at <= NOW(3) AND s.renews_at > NOW(3) - INTERVAL 7 DAY', 'plan_expired'),
  };
}
