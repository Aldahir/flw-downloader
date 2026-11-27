import { h, icon, fill } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { toast } from '../lib/toast.js';
import { store } from '../lib/store.js';
import { openAuth } from './auth-dialog.js';

const kz = (n) => `${Number(n).toLocaleString('pt-PT')} Kz`;

// Checkout for a Pro plan or extra storage (manual payment: bank transfer / Multicaixa Express).
// Needs an account. Step 1 is a summary where the person decides whether to go ahead: nothing is
// created until they confirm and accept the Terms. Step 2 creates the payment request, shows the
// reference and payment details, and takes the proof. A human approves it afterwards (#/admin).
export function openCheckout({ kind, itemId, label, amountKz, benefits = [] }, onDone) {
  if (!store.user) { openAuth('register', () => openCheckout({ kind, itemId, label, amountKz, benefits }, onDone)); return null; }
  const dlg = h('dialog', { 'aria-labelledby': 'checkout-title' }); document.body.append(dlg);
  const close = () => { dlg.close(); dlg.remove(); };
  const body = h('div', {});
  const title = h('h2', { id: 'checkout-title' }, `Checkout: ${label}`);
  dlg.append(h('div', { class: 'sheet' },
    h('div', { class: 'sheet-head' }, title, h('button', { class: 'icon-btn dark', 'aria-label': 'Fechar', onclick: close }, icon('x'))),
    body));
  dlg.addEventListener('cancel', () => setTimeout(() => dlg.remove(), 0));

  // ---- step 1: summary, decide ----
  const accept = h('input', { type: 'checkbox', id: 'co-accept' });
  const goBtn = h('button', { class: 'btn', disabled: true }, icon('zap'), 'Confirmar e ver dados de pagamento');
  accept.onchange = () => { goBtn.disabled = !accept.checked; };
  goBtn.onclick = () => { goBtn.disabled = true; pay(); };
  fill(body,
    h('div', { class: 'co-sum' },
      h('div', {}, h('span', { class: 'mut small' }, kind === 'plan' ? 'Plano' : 'Armazenamento extra'), h('b', { class: 'co-name' }, label)),
      h('div', { class: 'co-price' }, h('b', {}, kz(amountKz)), h('span', { class: 'mut small' }, kind === 'plan' ? 'por 30 dias' : 'por mês'))),
    benefits.length ? h('ul', { class: 'files' }, benefits.map((t) => h('li', {}, h('span', {}, icon('check'), ' ', t)))) : null,
    h('div', { class: 'msg warn' }, h('b', {}, 'Ainda não pagas nada. '), 'Ao confirmar, recebes uma referência e os dados para transferência ou Multicaixa Express. O plano é ativado depois de confirmarmos o comprovativo. Podes cancelar o pedido enquanto estiver por aprovar.'),
    h('label', { class: 'chk', for: 'co-accept' }, accept, h('span', {}, 'Li e aceito os ', h('a', { href: '#/termos', target: '_blank', rel: 'noopener' }, 'Termos e condições'), ', incluindo os limites do plano gratuito e a política de pagamento.')),
    h('div', { class: 'sheet-actions' }, h('button', { class: 'btn line', onclick: close }, 'Agora não'), goBtn));
  dlg.showModal();

  // ---- step 2: payment request ----
  async function pay() {
    fill(body, h('p', { class: 'mut' }, 'A criar o pedido…'));
    let cat, req;
    try { [cat, req] = await Promise.all([api('/api/billing/plans'), api('/api/me/payments', { body: { kind, itemId } })]); }
    catch (e) { fill(body, h('p', { class: 'msg bad' }, e.message), h('div', { class: 'sheet-actions' }, h('button', { class: 'btn line', onclick: close }, 'Fechar'))); return; }
    title.textContent = `Pagamento: ${label}`;
    const file = h('input', { type: 'file', accept: 'image/jpeg,image/png,image/webp,application/pdf', hidden: true });
    const status = h('p', { class: 'mut small', role: 'status' });
    const upBtn = h('button', { class: 'btn soft sm', onclick: () => file.click() }, icon('upload'), 'Escolher comprovativo…');
    file.onchange = async () => {
      const f = file.files[0]; file.value = ''; if (!f) return;
      status.textContent = 'A enviar…'; status.className = 'mut small';
      try {
        await api(`/api/me/payments/${req.id}/proof`, { method: 'POST', headers: { 'Content-Type': f.type || 'application/octet-stream' }, body: f });
        status.textContent = 'Comprovativo enviado. Assim que for aprovado, a conta é atualizada automaticamente.'; status.className = 'msg ok';
        toast('Comprovativo enviado.');
      } catch (e) { status.textContent = e.message; status.className = 'msg bad'; }
    };
    const i = cat.instructions;
    const instructions = [i.bankName && ['Banco', i.bankName], i.iban && ['IBAN', i.iban], i.multicaixa && ['Multicaixa Express', i.multicaixa]].filter(Boolean);
    fill(body,
      h('p', {}, 'Valor a pagar: ', h('b', {}, kz(req.amountKz))),
      h('p', {}, 'Referência (indica-a na transferência): ', h('code', {}, req.reference)),
      instructions.length
        ? h('div', { class: 'card', style: 'margin:10px 0' }, instructions.map(([l, v]) => h('p', { class: 'small', style: 'margin:4px 0' }, h('b', {}, `${l}: `), v)))
        : h('p', { class: 'msg warn' }, 'Os dados de pagamento ainda não foram configurados. Contacta o suporte antes de pagar.'),
      h('p', { class: 'mut small' }, 'Depois de pagares, envia aqui o comprovativo (print ou PDF). Revemos e ativamos manualmente; vês o estado em O meu perfil › Subscrição. Se mudares de ideias, cancela lá o pedido.'),
      h('div', { class: 'row' }, upBtn, file), status,
      h('div', { class: 'sheet-actions' }, h('a', { class: 'btn line', href: '#/conta/subscricao', onclick: close }, 'Ver os meus pedidos'), h('button', { class: 'btn', onclick: () => { close(); onDone?.(); } }, 'Concluir')));
  }
  return dlg;
}
