// Keep personal data only as long as it is needed (see the Privacy Policy, #/privacidade). Runs at
// start-up and then once a day. Downloaded files have their own expiry (plans.js / jobs.js).
export const RETENTION = {
  loginEventsDays: 365, // security history shown in "Segurança"
  mailLogDays: 365, // record of emails sent
  downloadUsageDays: 30, // daily free-plan counters
  qrScansDays: 730, // dynamic QR reports (no IP is stored, only a keyed hash)
};

export async function sweepPersonalData(pool, r = RETENTION) {
  const q = async (sql, args) => (await pool.query(sql, args))[0].affectedRows || 0;
  return {
    sessions: await q('DELETE FROM sessions WHERE expires_at < NOW(3)'),
    loginEvents: await q('DELETE FROM login_events WHERE at < NOW(3) - INTERVAL ? DAY', [r.loginEventsDays]),
    mailLog: await q('DELETE FROM mail_log WHERE created_at < NOW(3) - INTERVAL ? DAY', [r.mailLogDays]),
    downloadUsage: await q('DELETE FROM download_usage WHERE day < CURRENT_DATE - INTERVAL ? DAY', [r.downloadUsageDays]),
    loginLocks: await q('DELETE FROM login_locks WHERE GREATEST(until_ms, updated_ms) < ?', [Date.now() - 2 * 86_400_000]),
    throttles: await q('DELETE FROM throttles WHERE last_ms < ? AND start_ms < ?', [Date.now() - 2 * 86_400_000, Date.now() - 2 * 86_400_000]),
    resets: await q('DELETE FROM password_resets WHERE expires_ms < ?', [Date.now()]),
    pendingAccounts: await q("DELETE FROM users WHERE status='pending' AND created_at < NOW(3) - INTERVAL 7 DAY"),
    tickets: await q("DELETE FROM tickets WHERE status='closed' AND closed_at < NOW(3) - INTERVAL 24 MONTH"),
    qrScans: await q('DELETE FROM qr_scans WHERE at < NOW(3) - INTERVAL ? DAY', [r.qrScansDays]),
  };
}

export function startRetentionSweeper(pool, everyMs = 24 * 60 * 60 * 1000) {
  const run = () => sweepPersonalData(pool).catch((e) => console.error('Limpeza de dados antigos falhou:', e.message));
  run(); return setInterval(run, everyMs);
}
