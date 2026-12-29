import { h, icon, fill } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { toast } from '../lib/toast.js';

// "4 000 Kz" (pt-PT não agrupa números de 4 algarismos).
export const kz = (n) => `${String(Math.round(Number(n) || 0)).replace(/\B(?=(\d{3})+(?!\d))/g, ' ')} Kz`;
async function copy(text, what) {
  try { await navigator.clipboard.writeText(text); toast(`${what} copiado.`); }
  catch { toast('Não consegui copiar. Seleciona o texto e copia à mão.', 'bad'); }
}
const line = (label, value, show = value) => h('div', { class: 'pay-field' }, h('span', { class: 'mut small' }, label), h('b', { class: 'pay-value' }, show),
  h('button', { class: 'icon-btn', type: 'button', 'aria-label': `Copiar ${label.toLowerCase()}`, onclick: () => copy(String(value).replace(/\s/g, ''), label) }, icon('copy')));

// Como pagar (Multicaixa ou IBAN, dados do servidor) e envio do comprovativo de um pedido pendente.
export function PaymentSteps(data, request) {
  const i = data.payment;
  const file = h('input', { type: 'file', accept: 'image/jpeg,image/png,application/pdf', hidden: true });
  const status = h('p', { class: 'mut small', role: 'status' }, request.has_proof ? 'Comprovativo enviado, à espera de confirmação.' : 'Ainda não enviaste o comprovativo.');
  file.onchange = async () => {
    const f = file.files[0]; file.value = ''; if (!f) return;
    status.textContent = 'A enviar…'; status.className = 'mut small';
    const form = new FormData(); form.append('file', f);
    try { await api(`/api/billing/payments/${request.id}/proof`, { body: form }); status.textContent = 'Comprovativo enviado. O plano é ativado depois de confirmado.'; status.className = 'msg ok'; }
    catch (e) { status.textContent = e.message; status.className = 'msg bad'; }
  };
  const amount = () => line('Montante', request.amount_kz, kz(request.amount_kz));
  const methods = [
    i.entity && i.reference ? h('section', { class: 'pay-method' }, h('h3', {}, icon('phone'), ' Multicaixa Express ou ATM'), line('Entidade', i.entity), line('Referência', i.reference), amount()) : null,
    i.iban ? h('section', { class: 'pay-method' }, h('h3', {}, icon('layers'), ' Transferência bancária'), i.bank ? line('Banco', i.bank) : null, line('IBAN', i.iban), amount(), line('Descritivo', request.reference)) : null,
    i.multicaixa ? h('section', { class: 'pay-method' }, h('h3', {}, icon('phone'), ' Multicaixa Express (telemóvel)'), line('Número', i.multicaixa), amount()) : null,
  ].filter(Boolean);
  return h('div', { style: 'display:grid;gap:12px' },
    h('p', { class: 'mut small' }, `Pedido ${request.reference} · ${kz(request.amount_kz)}`),
    methods.length ? h('div', { class: 'pay-methods' }, methods) : h('p', { class: 'msg warn' }, 'Os dados de pagamento ainda não estão configurados. Contacta o suporte antes de pagar.'),
    h('p', { class: 'mut small' }, 'Depois de pagar, envia a fotografia ou o PDF do comprovativo (até 5 MB).'),
    h('div', { class: 'row' }, h('button', { class: 'btn soft sm', type: 'button', onclick: () => file.click() }, icon('upload'), 'Enviar comprovativo…'), file), status);
}

// Confirmar antes de criar o pedido; depois mostra como pagar.
export function openCheckout(plan, onDone) {
  const dlg = h('dialog', { 'aria-labelledby': 'checkout-title' }); document.body.append(dlg);
  const close = () => { dlg.close(); dlg.remove(); onDone?.(); };
  const body = h('div', { class: 'co-body' });
  const accept = h('input', { type: 'checkbox' });
  const go = h('button', { class: 'btn', disabled: true }, icon('zap'), 'Confirmar e ver como pagar');
  accept.onchange = () => { go.disabled = !accept.checked; };
  go.onclick = async () => {
    go.disabled = true;
    try {
      const { reference } = await api('/api/billing/payments', { body: { plan: plan.id } });
      const data = await api('/api/billing');
      fill(body, PaymentSteps(data, data.requests.find((r) => r.reference === reference)), h('div', { class: 'sheet-actions' }, h('button', { class: 'btn', onclick: close }, 'Concluir')));
    } catch (e) { fill(body, h('p', { class: 'msg bad' }, e.message), h('div', { class: 'sheet-actions' }, h('button', { class: 'btn line', onclick: close }, 'Fechar'))); }
  };
  fill(body,
    h('div', { class: 'co-sum' }, h('div', {}, h('span', { class: 'mut small' }, 'Plano'), h('b', { class: 'co-name' }, plan.label)), h('div', { class: 'co-price' }, h('b', {}, kz(plan.price)), h('span', { class: 'mut small' }, 'por 30 dias'))),
    h('ul', { class: 'files co-benefits' }, plan.benefits.map((t) => h('li', {}, h('span', {}, icon('check'), ' ', t)))),
    h('div', { class: 'msg warn' }, h('b', {}, 'Ainda não pagas nada. '), 'Ao confirmar, mostramos como pagar. O plano é ativado depois de confirmarmos o comprovativo.'),
    h('label', { class: 'chk' }, accept, h('span', {}, 'Li e aceito os ', h('a', { href: '/p/termos', target: '_blank', rel: 'noopener' }, 'Termos de utilização'), '.')),
    h('div', { class: 'sheet-actions' }, h('button', { class: 'btn line', onclick: close }, 'Agora não'), go));
  dlg.append(h('div', { class: 'sheet co-sheet' }, h('div', { class: 'sheet-head' }, h('h2', { id: 'checkout-title' }, `Checkout: ${plan.label}`), h('button', { class: 'icon-btn dark', 'aria-label': 'Fechar', onclick: close }, icon('x'))), body));
  dlg.addEventListener('cancel', () => setTimeout(() => { dlg.remove(); onDone?.(); }, 0));
  dlg.showModal();
}
