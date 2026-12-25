// Routes for upgrading to Pro / buying extra storage (manual payment requests reviewed by an
// admin) and the newsletter sign-up. Kept apart from routes-account.js because this is billing,
// not account/profile management.
import express from 'express';
import { PaymentError, MAX_PROOF } from './payments.js';
import { isAdminEmail } from './auth.js';
import { RequestError } from './account-requests.js';
import { TicketError } from './tickets.js';
import { CampaignError } from './campaigns.js';
import { clientInfo } from './client-info.js';
import { TEMPLATES, SAMPLE, renderEmail } from './email-templates.js';

const KNOWN = [PaymentError, RequestError, TicketError, CampaignError];
const wrap = (fn) => async (req, res) => {
  try { await fn(req, res); }
  catch (e) {
    if (KNOWN.some((K) => e instanceof K)) return res.status(e.status || 400).json({ error: e.message });
    console.error(e); res.status(500).json({ error: 'Não foi possível concluir. Tenta de novo.' });
  }
};
const signedIn = (req, res, next) => (req.user ? next() : res.status(401).json({ error: 'Entra na tua conta primeiro.' }));
const adminOnly = (req, res, next) => (req.user && isAdminEmail(req.user.email) ? next() : res.status(404).json({ error: 'Não encontrado.' }));
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

export function billingRoutes(app, { payments, mailer, requests, newsletter, tickets, campaigns }) {
  app.get('/api/billing/plans', wrap(async (_req, res) => res.json(payments.catalogue())));

  app.post('/api/me/payments', signedIn, wrap(async (req, res) => {
    const r = await payments.create(req.user.id, req.body || {});
    mailer.send(req.user.email, 'payment_pending', { ...r, name: req.user.name }).catch(() => {});
    res.json(r);
  }));
  app.post('/api/me/payments/:id/proof', signedIn, express.raw({ type: ['image/*', 'application/pdf'], limit: MAX_PROOF }), wrap(async (req, res) => {
    const { replaced } = await payments.proof(req.user.id, req.params.id, req.body, req.headers['content-type']); res.json({ ok: true });
    const d = await payments.describe(req.params.id);
    mailer.send(req.user.email, replaced ? 'payment_proof_replaced' : 'payment_proof_received', { ...d, name: req.user.name }).catch(() => {}); mailer.admins('admin_payment', { ...d, email: req.user.email }).catch(() => {});
  }));
  app.get('/api/me/payments', signedIn, wrap(async (req, res) => res.json({ requests: await payments.mine(req.user.id) })));
  app.delete('/api/me/payments/:id', signedIn, wrap(async (req, res) => { const d = await payments.cancel(req.user.id, req.params.id); res.json({ ok: true }); mailer.send(req.user.email, 'payment_cancelled', { ...d, name: req.user.name }).catch(() => {}); }));

  // ---- newsletter: sign up (no account needed), cancel from the settings or from the link in the emails ----
  app.post('/api/newsletter', wrap(async (req, res) => {
    const email = String(req.body?.email || '').trim().toLowerCase();
    if (!EMAIL_RE.test(email) || email.length > 200) return res.status(400).json({ error: 'Esse email não parece válido.' });
    await newsletter.subscribe(email, req.user?.email === email ? req.user.id : null);
    res.json({ ok: true });
  }));
  app.get('/api/me/newsletter', signedIn, wrap(async (req, res) => res.json({ subscribed: await newsletter.isSubscribed(req.user.email) })));
  app.put('/api/me/newsletter', signedIn, wrap(async (req, res) => {
    if (req.body?.subscribed === true) await newsletter.subscribe(req.user.email, req.user.id); else await newsletter.cancel(req.user.email);
    res.json({ subscribed: await newsletter.isSubscribed(req.user.email) });
  }));
  // Opening the link only shows a button, so email scanners that follow links don't cancel by accident.
  const page = (body) => `<!doctype html><html lang="pt"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Newsletter · FLW Downloader</title><link rel="stylesheet" href="/css/tokens.css"><link rel="stylesheet" href="/css/base.css"><link rel="stylesheet" href="/css/components.css"><main class="wrap" style="padding:64px 0;max-width:560px"><div class="card">${body}</div></main></html>`;
  app.get('/newsletter/cancelar/:token', wrap(async (req, res) => res.set('Referrer-Policy', 'no-referrer').type('html').send(page(await newsletter.validToken(req.params.token)
    ? '<h1>Cancelar a newsletter?</h1><p>Deixas de receber novidades do FLW Downloader.</p><form method="post"><button class="btn" type="submit">Cancelar a newsletter</button></form>' : '<h1>Link inválido</h1><p>Esta subscrição já não existe.</p>'))));
  app.post('/newsletter/cancelar/:token', wrap(async (req, res) => { await newsletter.cancelByToken(req.params.token); res.type('html').send(page('<h1>Subscrição cancelada</h1><p>Não vais receber mais novidades.</p><p><a href="/">Voltar ao site</a></p>')); }));

  // ---- contact, complaints and refunds ----
  app.post('/api/contact', wrap(async (req, res) => res.json(await tickets.create(req.body || {}, req.user, clientInfo(req).ipHash))));
  app.get('/api/admin/tickets', adminOnly, wrap(async (_req, res) => res.json({ tickets: await tickets.open() })));
  app.post('/api/admin/tickets/:id/reply', adminOnly, wrap(async (req, res) => res.json(await tickets.reply(req.params.id, req.body?.text))));
  // ---- announcements ----
  app.post('/api/admin/campaigns/:template', adminOnly, wrap(async (req, res) => res.json(await campaigns.send(req.params.template, req.body || {}, { dryRun: req.body?.dryRun === true }))));

  // ---- reviewed by an admin (ADMIN_EMAILS in .env) ----
  app.get('/api/admin/payments', adminOnly, wrap(async (_req, res) => res.json({ requests: await payments.pending() })));
  app.post('/api/admin/payments/:id/approve', adminOnly, wrap(async (req, res) => {
    const r = await payments.approve(req.params.id);
    if (r.userEmail) mailer.send(r.userEmail, 'payment_approved', r).catch(() => {});
    res.json({ ok: true });
  }));
  app.post('/api/admin/payments/:id/reject', adminOnly, wrap(async (req, res) => {
    const r = await payments.reject(req.params.id, req.body?.note);
    if (r.userEmail) mailer.send(r.userEmail, 'payment_rejected', r).catch(() => {});
    res.json({ ok: true });
  }));

  // ---- accounts waiting to be deleted ----
  app.get('/api/admin/accounts', adminOnly, wrap(async (_req, res) => res.json({ requests: await requests.pending(), mailReady: mailer.configured, failing: await mailer.failing() })));
  app.post('/api/admin/accounts/:id/complete', adminOnly, wrap(async (req, res) => res.json(await requests.complete(req.params.id))));
  app.post('/api/admin/accounts/:id/reactivate', adminOnly, wrap(async (req, res) => { await requests.reactivate(req.params.id); res.json({ ok: true }); }));
  // ---- email templates, with sample data ----
  app.get('/api/admin/emails', adminOnly, wrap(async (_req, res) => res.json({ templates: Object.keys(TEMPLATES).map((name) => ({ name, subject: renderEmail(name, SAMPLE).subject })) })));
  app.get('/api/admin/emails/:name', adminOnly, wrap(async (req, res) => { if (!Object.hasOwn(TEMPLATES, req.params.name)) return res.sendStatus(404); return res.type('html').send(renderEmail(req.params.name, SAMPLE).html); }));
}
