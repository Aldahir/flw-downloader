// Web-app routes for accounts: sign-in, profile, photo, settings, subscription, security, history, API keys and dynamic QR codes.
import express from 'express';
import { AuthError, setCookie, clearCookie } from './auth.js';
import { KeyError } from './api-keys.js';
import { QrDynError } from './qr-dynamic.js';
import { AvatarError, MAX_UPLOAD } from './avatar.js';
import { clientInfo } from './client-info.js';
import { PLATFORMS } from './platforms.js';
import { usedBytes } from './jobs.js';
import { RequestError } from './account-requests.js';
import { RecoveryError } from './password-recovery.js';

const KNOWN = [AuthError, KeyError, QrDynError, AvatarError, RequestError, RecoveryError];
const wrap = (fn) => async (req, res) => {
  try { await fn(req, res); }
  catch (e) {
    if (KNOWN.some((K) => e instanceof K)) return res.status(e.status || 400).json({ ...e.extra, error: e.message });
    console.error(e); res.status(500).json({ error: 'Não foi possível concluir. Tenta de novo.' });
  }
};
const signedIn = (req, res, next) => (req.user ? next() : res.status(401).json({ error: 'Entra na tua conta primeiro.' }));
const publicBase = (req) => (process.env.PUBLIC_URL || `${req.protocol}://${req.get('host')}`).replace(/\/$/, '');

export function accountRoutes(app, { pool, auth, keys, qrs, jobsDb, payments, avatars, requests, recovery, activation, newsletter, mailer }) {
  const tell = (req, template, data = {}) => mailer.send(req.user.email, template, { name: req.user.name, at: Date.now(), ...data }).catch((e) => console.error('[mailer]', e.message));
  const shortUrl = (req, q) => ({ ...q, shortUrl: `${publicBase(req)}/q/${q.code}` });

  app.get('/api/auth/me', wrap(async (req, res) => res.json({ user: req.user, platforms: PLATFORMS.map(({ id, label }) => ({ id, label })), settings: req.user ? await auth.settings(req.user.id) : null })));
  app.post('/api/auth/register', wrap(async (req, res) => {
    const b = req.body || {}; const pending = activation.required(); const client = clientInfo(req);
    const { user, token } = await auth.register(b, client, { pending });
    mailer.send(user.email, 'account_created', { name: user.name, email: user.email, at: Date.now(), pending }).catch(() => {});
    if (pending) { await activation.sendCode(user.email); return res.json({ activate: true, email: user.email }); }
    setCookie(res, token); res.json({ user });
    mailer.send(user.email, 'welcome', { name: user.name }).catch(() => {});
    if (b.newsletter === true) newsletter.subscribe(user.email, user.id).catch((e) => console.error(e.message));
  }));
  app.post('/api/auth/activate', wrap(async (req, res) => {
    const c = clientInfo(req); const { user, token } = await activation.activate(req.body || {}, c, c.ipHash);
    setCookie(res, token); res.json({ user, settings: await auth.settings(user.id) });
    if (req.body?.newsletter === true) newsletter.subscribe(user.email, user.id).catch((e) => console.error(e.message));
  }));
  app.post('/api/auth/login', wrap(async (req, res) => {
    try { const { user, token } = await auth.login(req.body || {}, clientInfo(req)); setCookie(res, token); res.json({ user, settings: await auth.settings(user.id) }); }
    catch (e) { if (e.extra?.activate) activation.sendCode(req.body.email).catch((x) => console.error(x.message)); throw e; } // the password was right
  }));
  app.post('/api/auth/logout', wrap(async (req, res) => { await auth.logout(req.token); clearCookie(res); res.json({ ok: true }); }));
  app.post('/api/auth/password', signedIn, wrap(async (req, res) => { await auth.changePassword(req.user.id, { current: req.body?.current, next: req.body?.next }, req.token); res.json({ ok: true }); mailer.send(req.user.email, 'password_changed', { name: req.user.name, at: Date.now() }).catch(() => {}); }));
  // Forgot the password: a code by email or SMS (password-recovery.js).
  app.get('/api/auth/recover', (_req, res) => res.json(recovery.channels()));
  app.post('/api/auth/recover', wrap(async (req, res) => res.json(await recovery.start(req.body || {}, clientInfo(req).ipHash))));
  app.post('/api/auth/recover/verify', wrap(async (req, res) => res.json(await recovery.verify(req.body || {}, clientInfo(req).ipHash))));
  app.post('/api/auth/recover/reset', wrap(async (req, res) => res.json(await recovery.reset(req.body || {}))));
  // Asking to delete the account deactivates it; the team completes it and confirms by email (account-requests.js).
  app.delete('/api/auth/account', signedIn, wrap(async (req, res) => { const r = await requests.requestDeletion(req.user, req.body?.password); clearCookie(res); res.json(r); }));

  // ---- API keys ----
  app.get('/api/auth/keys', signedIn, wrap(async (req, res) => res.json({ keys: await keys.list(req.user.id) })));
  app.post('/api/auth/keys', signedIn, wrap(async (req, res) => { const k = await keys.create(req.user.id, req.body?.name); res.json(k); mailer.send(req.user.email, 'api_key_created', { name: req.user.name, keyName: k.record.name, at: Date.now() }).catch(() => {}); }));
  app.delete('/api/auth/keys/:id', signedIn, wrap(async (req, res) => { const keyName = await keys.revoke(req.user.id, req.params.id); res.json({ ok: true }); tell(req, 'api_key_deleted', { keyName }); }));

  // ---- profile ----
  app.patch('/api/me', signedIn, wrap(async (req, res) => { const user = await auth.updateName(req.user.id, req.body?.name); res.json({ user }); if (user.name !== req.user.name) tell(req, 'account_updated', { changes: 'Nome' }); }));
  app.patch('/api/me/profile', signedIn, wrap(async (req, res) => { const { user, changed } = await auth.updateProfile(req.user.id, req.body || {}); res.json({ user }); if (changed.length) tell(req, 'account_updated', { changes: changed.join(', ') }); }));
  app.delete('/api/me/profile/legacy', signedIn, wrap(async (req, res) => res.json({ user: await auth.clearLegacyProfile(req.user.id) })));

  // A copy of everything we keep about the account: asked for here, announced by email, downloaded after signing in.
  app.get('/api/me/export', signedIn, wrap(async (req, res) => res.json({ request: await requests.latestExport(req.user.id) })));
  app.post('/api/me/export', signedIn, wrap(async (req, res) => { res.json({ request: await requests.requestExport(req.user) }); requests.processExports().catch((e) => console.error(e)); }));
  app.get('/api/me/export/:id/file', signedIn, wrap(async (req, res) => {
    const f = await requests.exportFile(req.user.id, req.params.id); if (!f) throw new RequestError('Esse ficheiro já não está disponível.', 404);
    res.set('Cache-Control', 'private, no-store'); res.download(f, 'flw-os-meus-dados.zip', { cacheControl: false });
  }));
  app.post('/api/me/avatar', signedIn, express.raw({ type: 'image/*', limit: MAX_UPLOAD }), wrap(async (req, res) => {
    if (!Buffer.isBuffer(req.body) || !req.body.length) throw new AvatarError('Escolhe uma imagem (JPG, PNG, WebP ou GIF).');
    const { url, bytes } = await avatars.save(req.user.id, req.body);
    res.json({ user: await auth.setAvatar(req.user.id, url), bytes }); tell(req, 'account_updated', { changes: 'Foto de perfil' });
  }));
  app.delete('/api/me/avatar', signedIn, wrap(async (req, res) => { avatars.remove(req.user.id); res.json({ user: await auth.setAvatar(req.user.id, null) }); tell(req, 'account_updated', { changes: 'Foto de perfil removida' }); }));
  app.get('/api/me/settings', signedIn, wrap(async (req, res) => res.json(await auth.settings(req.user.id))));
  app.put('/api/me/settings', signedIn, wrap(async (req, res) => res.json(await auth.saveSettings(req.user.id, req.body || {}))));
  app.get('/api/me/subscription', signedIn, wrap(async (req, res) => {
    const [sub, limits, k] = await Promise.all([auth.subscription(req.user.id), auth.planLimits(req.user.id), keys.list(req.user.id)]);
    const usedMB = Math.round(usedBytes(req.user.id) / (1024 * 1024));
    res.json({
      ...sub, limits: { label: limits.label, benefits: limits.benefits, maxParallel: limits.maxParallel, priority: limits.priority, qrPerDay: limits.api.qrPerDay, videosPerDay: limits.api.videosPerDay, storageMB: limits.storageMB },
      storage: { usedMB, quotaMB: limits.storageMB, pct: Math.min(100, Math.round((usedMB / limits.storageMB) * 100)) },
      usageToday: { qr: k.reduce((s, x) => s + x.usage.qr, 0), videos: k.reduce((s, x) => s + x.usage.videos, 0) }, keys: k.length,
    });
  }));

  // ---- security ----
  app.get('/api/me/sessions', signedIn, wrap(async (req, res) => { const [sessions, events] = await Promise.all([auth.sessions(req.user.id, req.token), auth.loginEvents(req.user.id)]); res.json({ sessions, events }); }));
  app.delete('/api/me/sessions/:id', signedIn, wrap(async (req, res) => { await auth.revokeSession(req.user.id, req.params.id); res.json({ ok: true }); tell(req, 'sessions_ended'); }));
  app.post('/api/me/sessions/revoke-others', signedIn, wrap(async (req, res) => { await auth.revokeOthers(req.user.id, req.token); res.json({ ok: true }); tell(req, 'sessions_ended'); }));

  // ---- history ----
  app.get('/api/me/history', signedIn, wrap(async (req, res) => res.json({ ...(await jobsDb.history(req.user.id, req.query)), summary: await jobsDb.summary(req.user.id) })));

  // ---- dynamic QR codes and their scan reports ----
  app.get('/api/me/qr', signedIn, wrap(async (req, res) => res.json({ codes: (await qrs.list(req.user.id)).map((q) => shortUrl(req, q)) })));
  app.post('/api/me/qr', signedIn, wrap(async (req, res) => res.json({ code: shortUrl(req, await qrs.create(req.user.id, req.body || {})) })));
  app.patch('/api/me/qr/:id', signedIn, wrap(async (req, res) => res.json({ code: shortUrl(req, await qrs.update(req.user.id, req.params.id, req.body || {})) })));
  app.delete('/api/me/qr/:id', signedIn, wrap(async (req, res) => { await qrs.remove(req.user.id, req.params.id); res.json({ ok: true }); }));
  app.get('/api/me/qr/:id/stats', signedIn, wrap(async (req, res) => { const s = await qrs.stats(req.user.id, req.params.id, req.query.days); res.json({ ...s, qr: shortUrl(req, s.qr) }); }));

  // Public: what the printed QR opens. 302 (not 301) so the destination can change without browsers caching it.
  app.get('/q/:code', async (req, res) => {
    try {
      const r = await qrs.open(req.params.code, clientInfo(req), req.headers.referer);
      if (r.status === 302) return res.redirect(302, r.target);
      res.status(r.status).type('text').send(r.status === 410 ? 'Este código QR foi desativado.' : 'Código QR não encontrado.');
    } catch (e) { console.error(e); res.status(500).type('text').send('Não foi possível abrir este código.'); }
  });
}
