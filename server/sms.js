// SMS through any HTTP gateway that takes a JSON POST with a bearer key. Off until SMS_API_URL is set:
//   SMS_API_URL, SMS_API_KEY, SMS_SENDER, and the field names if they differ: SMS_FIELD_TO, SMS_FIELD_TEXT, SMS_FIELD_FROM
// Local Angolan numbers (9xx xxx xxx) get +244.
export function normalizePhone(p) {
  const s = String(p || '').replace(/[\s().-]/g, '').replace(/^00/, '+');
  if (/^9\d{8}$/.test(s)) return `+244${s}`;
  if (/^2449\d{8}$/.test(s)) return `+${s}`;
  return /^\+[1-9]\d{7,14}$/.test(s) ? s : null;
}

export function createSms(env = process.env) {
  let url = null;
  try { const u = new URL(env.SMS_API_URL || ''); if (u.protocol === 'https:' || ['127.0.0.1', 'localhost'].includes(u.hostname)) url = u.href; else console.warn('SMS_API_URL tem de usar https.'); } catch { /* not set */ }
  return {
    configured: !!url,
    async send(phone, text) {
      const to = normalizePhone(phone); if (!url || !to) return false;
      const body = { [env.SMS_FIELD_TO || 'to']: to, [env.SMS_FIELD_TEXT || 'text']: text, ...(env.SMS_SENDER ? { [env.SMS_FIELD_FROM || 'from']: env.SMS_SENDER } : {}) };
      const r = await fetch(url, { method: 'POST', redirect: 'error', signal: AbortSignal.timeout(10_000), headers: { 'Content-Type': 'application/json', ...(env.SMS_API_KEY ? { Authorization: `Bearer ${env.SMS_API_KEY}` } : {}) }, body: JSON.stringify(body) });
      if (!r.ok) throw new Error(`o serviço de SMS respondeu ${r.status}`);
      return true;
    },
  };
}
