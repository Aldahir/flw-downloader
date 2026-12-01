import { h, fill, icon } from '../lib/dom.js';
import { Skeleton } from '../lib/skeleton.js';
import { api } from '../lib/api.js';
import { store } from '../lib/store.js';
import { toast } from '../lib/toast.js';

const KIND = { plan: 'Plano', storage_addon: 'Armazenamento extra' };

// Announcements: says how many people will get it before sending.
function campaigns(ready) {
  const area = (p) => h('textarea', { class: 'input', rows: 3, maxlength: 2000, 'aria-label': p, placeholder: p }); const chk = (t) => { const i = h('input', { type: 'checkbox' }); return [i, h('label', { class: 'chk' }, i, t)]; };
  const go = (template, body) => async (e) => { const b = e.currentTarget; b.disabled = true; try { const { recipients } = await api(`/api/admin/campaigns/${template}`, { body: { ...body(), dryRun: true } }); if (recipients && confirm(`Enviar a ${recipients} ${recipients === 1 ? 'pessoa' : 'pessoas'}?`)) { await api(`/api/admin/campaigns/${template}`, { body: body() }); toast('Envio iniciado.'); } else if (!recipients) toast('Não há ninguém para receber este anúncio.', 'bad'); } catch (er) { toast(er.message, 'bad'); } b.disabled = !ready; };
  const card = (t, d, template, body, ...fields) => h('article', { class: 'card', style: 'margin-bottom:14px;display:grid;gap:10px' }, h('h3', { style: 'margin:0' }, t), h('p', { class: 'mut small', style: 'margin:0' }, d), fields, h('button', { class: 'btn soft sm', style: 'justify-self:start', disabled: !ready, onclick: go(template, body) }, icon('mail'), 'Enviar…'));
  const [pv, pvL] = chk('Política de privacidade'), [tm, tmL] = chk('Termos de uso'), sum = area('O que mudou, em poucas linhas'), date = h('input', { class: 'input', maxlength: 60, 'aria-label': 'Em vigor a partir de', placeholder: 'Em vigor a partir de (ex.: 15 de dezembro de 2026)' }), plans = area('Texto (opcional)');
  return [card('Alteração de políticas', 'Para todas as contas ativas.', 'policy_updated', () => ({ privacy: pv.checked, terms: tm.checked, summary: sum.value, date: date.value }), h('div', { class: 'row' }, pvL, tmL), sum, date),
    card('Dados de pagamento alterados', 'Para quem tem pagamentos por confirmar. O email não inclui o IBAN nem a referência.', 'payment_data_changed', () => ({})),
    card('Novos planos', 'Para quem subscreveu a newsletter.', 'new_plans', () => ({ summary: plans.value }), plans)];
}

export function AdminPage() {
  const root = h('div', { class: 'wrap' });
  if (!store.user?.isAdmin) { fill(root, h('div', { class: 'page-head' }, h('h1', {}, 'Admin')), h('p', { class: 'msg bad' }, 'Esta página é só para administradores.')); return root; }

  async function draw() {
    fill(root, h('div', { class: 'page-head' }, h('h1', {}, 'Pagamentos por aprovar')), Skeleton({ lines: 3 }));
    let requests, acc, templates, tickets; try { [{ requests }, acc, { templates }, { tickets }] = await Promise.all([api('/api/admin/payments'), api('/api/admin/accounts'), api('/api/admin/emails'), api('/api/admin/tickets')]); } catch (e) { return fill(root, h('p', { class: 'msg bad' }, e.message)); }
    const rows = requests.length ? requests.map((r) => {
      const note = h('input', { class: 'input', placeholder: 'Motivo (se rejeitares)', style: 'flex:1 1 200px' });
      return h('article', { class: 'card', style: 'margin-bottom:14px' },
        h('div', { class: 'row', style: 'justify-content:space-between' },
          h('div', {}, h('h3', {}, `${KIND[r.kind] || r.kind}: ${r.itemId}`), h('p', { class: 'mut small' }, `${r.userName} · ${r.userEmail}`), h('p', { class: 'small' }, `${r.amountKz} Kz · ref. ${r.reference} · ${new Date(r.createdAt).toLocaleString('pt-PT')}`)),
          r.proofUrl ? h('a', { class: 'btn soft sm', href: r.proofUrl, target: '_blank', rel: 'noopener noreferrer' }, icon('file-play'), 'Ver comprovativo') : h('span', { class: 'pill bad' }, 'Sem comprovativo')),
        h('div', { class: 'row', style: 'margin-top:12px' }, note,
          h('button', { class: 'btn sm', onclick: async () => { try { await api(`/api/admin/payments/${r.id}/approve`, { method: 'POST', body: {} }); toast('Aprovado.'); draw(); } catch (e) { toast(e.message, 'bad'); } } }, icon('check'), 'Aprovar'),
          h('button', { class: 'btn danger sm', onclick: async () => { try { await api(`/api/admin/payments/${r.id}/reject`, { method: 'POST', body: { note: note.value } }); toast('Rejeitado.'); draw(); } catch (e) { toast(e.message, 'bad'); } } }, 'Rejeitar')));
    }) : [h('p', { class: 'mut' }, 'Não há pedidos por aprovar.')];
    fill(root, h('div', { class: 'page-head' }, h('h1', {}, 'Pagamentos por aprovar'), h('p', {}, 'Confirma o comprovativo fora daqui (banco/Multicaixa) antes de aprovar.')), ...rows,
      h('h2', {}, 'Contas à espera de serem apagadas'),
      acc.mailReady ? null : h('p', { class: 'msg warn' }, 'O envio de emails não está configurado (SMTP_URL): não é possível concluir, porque o utilizador tem de receber a confirmação.'),
      ...(acc.requests.length ? acc.requests.map((r) => h('article', { class: 'card', style: 'margin-bottom:14px' },
        h('h3', {}, r.name), h('p', { class: 'mut small' }, `${r.email} · pedido ${r.id} · ${new Date(r.createdAt).toLocaleString('pt-PT')}`),
        h('p', { class: 'small' }, `${r.jobs} trabalhos (serão apagados) · ${r.payments} pagamentos (ficam registados)`, r.openPayments ? h('b', { class: 'bad' }, ` · ${r.openPayments} por confirmar`) : null),
        h('div', { class: 'row', style: 'margin-top:12px' },
          h('button', { class: 'btn danger sm', disabled: !acc.mailReady || r.openPayments > 0, onclick: async () => { if (!confirm(`Apagar definitivamente a conta de ${r.email}? Não dá para desfazer.`)) return; try { const x = await api(`/api/admin/accounts/${r.id}/complete`, { body: {} }); toast(x.sent ? 'Conta apagada e utilizador avisado.' : 'Conta apagada. O email falhou e vai ser tentado de novo.'); draw(); } catch (e) { toast(e.message, 'bad'); } } }, 'Concluir e avisar'),
          h('button', { class: 'btn line sm', onclick: async () => { try { await api(`/api/admin/accounts/${r.id}/reactivate`, { body: {} }); toast('Conta reativada.'); draw(); } catch (e) { toast(e.message, 'bad'); } } }, 'Reativar')))) : [h('p', { class: 'mut' }, 'Nenhuma conta à espera.')]),
      acc.failing.length ? h('p', { class: 'msg bad' }, `${acc.failing.length} emails não foram entregues: ${acc.failing.slice(0, 5).map((f) => `${f.template} para ${f.to_email}`).join('; ')}`) : null,
      h('h2', {}, 'Mensagens e reclamações'),
      ...(tickets.length ? tickets.map((t) => { const reply = h('textarea', { class: 'input', rows: 4, maxlength: 4000, 'aria-label': `Resposta a ${t.id}`, placeholder: 'Resposta (segue por email)' }); return h('article', { class: 'card', style: 'margin-bottom:14px;display:grid;gap:8px' },
        h('div', { class: 'row', style: 'justify-content:space-between' }, h('h3', { style: 'margin:0' }, t.subject), h('span', { class: `pill ${t.kind === 'contact' ? '' : 'bad'}` }, t.kindLabel)),
        h('p', { class: 'mut small', style: 'margin:0' }, `${t.name} · ${t.email} · ${t.id} · ${new Date(t.createdAt).toLocaleString('pt-PT')}${t.reference ? ` · pagamento ${t.reference}` : ''}`),
        h('p', { style: 'margin:0;white-space:pre-wrap;overflow-wrap:anywhere' }, t.message), reply,
        h('button', { class: 'btn sm', style: 'justify-self:start', disabled: !acc.mailReady, onclick: async (e) => { e.currentTarget.disabled = true; try { await api(`/api/admin/tickets/${t.id}/reply`, { body: { text: reply.value } }); toast('Resposta enviada.'); draw(); } catch (er) { toast(er.message, 'bad'); e.target.disabled = false; } } }, icon('mail'), 'Responder e fechar')); }) : [h('p', { class: 'mut' }, 'Nenhuma mensagem por responder.')]),
      h('h2', {}, 'Anúncios por email'), ...campaigns(acc.mailReady),
      h('h2', {}, 'Modelos de email'),
      h('ul', { class: 'files' }, templates.map((t) => h('li', {}, h('a', { href: `/api/admin/emails/${t.name}`, target: '_blank', rel: 'noopener' }, t.subject), h('span', { class: 'mut small' }, t.name)))));
  }
  draw();
  return root;
}
