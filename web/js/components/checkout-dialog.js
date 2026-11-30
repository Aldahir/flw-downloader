import { h, icon, fill } from '../lib/dom.js';
import { api } from '../lib/api.js';
import { toast } from '../lib/toast.js';
import { store } from '../lib/store.js';
import { openAuth } from './auth-dialog.js';

// "4 000 Kz" (pt-PT does not group 4-digit numbers, so group by hand with a thin space).
export const kz = (n) => `${String(Math.round(Number(n) || 0)).replace(/\B(?=(\d{3})+(?!\d))/g, ' ')} Kz`;
const spaced = (s, n = 4) => String(s).replace(new RegExp(`(.{${n}})(?=.)`, 'g'), '$1 '); // IBAN in groups of 4

async function copy(text, what) {
  try { await navigator.clipboard.writeText(text); toast(`${what} copiado.`); }
  catch { toast('Não consegui copiar. Seleciona o texto e copia à mão.', 'bad'); }
}
// One "label: value [copy]" line of payment data.
const field = (label, value, { show = value, copyAs = label } = {}) => h('div', { class: 'pay-field' },
  h('span', { class: 'mut small' }, label), h('b', { class: 'pay-value' }, show),
  h('button', { class: 'icon-btn', type: 'button', 'aria-label': `Copiar ${label.toLowerCase()}`, title: 'Copiar', onclick: () => copy(String(value).replace(/\s/g, ''), copyAs) }, icon('copy')));

// Checkout for a Pro plan or extra storage (manual payment: Multicaixa reference or bank transfer).
// Needs an account. Step 1 is a summary where the person decides whether to go ahead: nothing is
// created until they confirm and accept the Terms. Step 2 creates the payment request, shows how to
// pay, and takes the proof. A human approves it afterwards (#/admin).
export function openCheckout({ kind, itemId, label, amountKz, benefits = [] }, onDone) {
  if (!store.user) { openAuth('register', () => openCheckout({ kind, itemId, label, amountKz, benefits }, onDone)); return null; }
  const dlg = h('dialog', { 'aria-labelledby': 'checkout-title' }); document.body.append(dlg);
  const close = () => { dlg.close(); dlg.remove(); };
  const body = h('div', { class: 'co-body' });
  const title = h('h2', { id: 'checkout-title' }, `Checkout: ${label}`);
  dlg.append(h('div', { class: 'sheet co-sheet' },
    h('div', { class: 'sheet-head' }, title, h('button', { class: 'icon-btn dark', 'aria-label': 'Fechar', onclick: close }, icon('x'))),
    body));
  dlg.addEventListener('cancel', () => setTimeout(() => dlg.remove(), 0));

  // ---- step 1: summary, decide ----
  const accept = h('input', { type: 'checkbox', id: 'co-accept' });
  const goBtn = h('button', { class: 'btn', disabled: true }, icon('zap'), 'Confirmar e ver como pagar');
  accept.onchange = () => { goBtn.disabled = !accept.checked; };
  goBtn.onclick = () => { goBtn.disabled = true; pay(); };
  fill(body,
    h('div', { class: 'co-sum' },
      h('div', {}, h('span', { class: 'mut small' }, kind === 'plan' ? 'Plano' : 'Armazenamento extra'), h('b', { class: 'co-name' }, label)),
      h('div', { class: 'co-price' }, h('b', {}, kz(amountKz)), h('span', { class: 'mut small' }, kind === 'plan' ? 'por 30 dias' : 'por mês'))),
    benefits.length ? h('ul', { class: 'files co-benefits' }, benefits.map((t) => h('li', {}, h('span', {}, icon('check'), ' ', t)))) : null,
    h('div', { class: 'msg warn' }, h('b', {}, 'Ainda não pagas nada. '), 'Ao confirmar, mostramos como pagar por Multicaixa Express (referência) ou transferência bancária. O plano é ativado depois de confirmarmos o comprovativo. Podes cancelar o pedido enquanto estiver por aprovar.'),
    h('label', { class: 'chk', for: 'co-accept' }, accept, h('span', {}, 'Li e aceito os ', h('a', { href: '#/termos', target: '_blank', rel: 'noopener' }, 'Termos e condições'), ', incluindo os limites do plano gratuito e a política de pagamento.')),
    h('div', { class: 'sheet-actions' }, h('button', { class: 'btn line', onclick: close }, 'Agora não'), goBtn));
  dlg.showModal();

  // ---- step 2: how to pay, then the proof ----
  async function pay() {
    fill(body, h('p', { class: 'mut' }, 'A criar o pedido…'));
    let cat, req;
    try { [cat, req] = await Promise.all([api('/api/billing/plans'), api('/api/me/payments', { body: { kind, itemId } })]); }
    catch (e) { fill(body, h('p', { class: 'msg bad' }, e.message), h('div', { class: 'sheet-actions' }, h('button', { class: 'btn line', onclick: close }, 'Fechar'))); return; }
    title.textContent = `Pagamento: ${label}`;
    const i = cat.instructions;
    const file = h('input', { type: 'file', accept: 'image/jpeg,image/png,image/webp,application/pdf', hidden: true });
    const status = h('p', { class: 'mut small', role: 'status' }, 'Ainda não enviaste o comprovativo.');
    const upBtn = h('button', { class: 'btn soft sm', onclick: () => file.click() }, icon('upload'), 'Enviar comprovativo…');
    file.onchange = async () => {
      const f = file.files[0]; file.value = ''; if (!f) return;
      status.textContent = 'A enviar…'; status.className = 'mut small';
      try {
        await api(`/api/me/payments/${req.id}/proof`, { method: 'POST', headers: { 'Content-Type': f.type || 'application/octet-stream' }, body: f });
        status.textContent = 'Comprovativo enviado. Assim que for aprovado, a conta é atualizada automaticamente.'; status.className = 'msg ok';
        upBtn.replaceChildren(icon('upload'), 'Substituir comprovativo…'); toast('Comprovativo enviado.');
      } catch (e) { status.textContent = e.message; status.className = 'msg bad'; }
    };

    const methods = [
      i.entity && i.reference ? h('section', { class: 'pay-method', 'aria-labelledby': 'pm-mcx' },
        h('h3', { id: 'pm-mcx' }, icon('phone'), ' Multicaixa Express ou ATM'),
        h('p', { class: 'mut small' }, 'Escolhe ', h('b', {}, 'Pagamentos › Pagamento por referência'), ' e usa estes dados:'),
        field('Entidade', i.entity), field('Referência', i.reference), field('Montante', req.amountKz, { show: kz(req.amountKz) })) : null,
      i.iban ? h('section', { class: 'pay-method', 'aria-labelledby': 'pm-iban' },
        h('h3', { id: 'pm-iban' }, icon('layers'), ' Transferência bancária'),
        i.bankName ? field('Banco', i.bankName) : null,
        field('IBAN', i.iban, { show: spaced(i.iban) }), field('Montante', req.amountKz, { show: kz(req.amountKz) }),
        field('Descritivo', req.reference, { copyAs: 'Código do pedido' })) : null,
      i.multicaixa ? h('section', { class: 'pay-method', 'aria-labelledby': 'pm-phone' },
        h('h3', { id: 'pm-phone' }, icon('phone'), ' Multicaixa Express (telemóvel)'),
        field('Número', i.multicaixa), field('Montante', req.amountKz, { show: kz(req.amountKz) })) : null,
    ].filter(Boolean);

    fill(body,
      h('div', { class: 'co-sum' },
        h('div', {}, h('span', { class: 'mut small' }, 'Valor a pagar'), h('b', { class: 'co-name' }, kz(req.amountKz))),
        h('div', { class: 'co-price' }, h('span', { class: 'mut small' }, 'Código do pedido'), h('code', { class: 'co-code' }, req.reference))),
      h('div', { class: 'co-step' }, h('h3', {}, h('span', { class: 'num' }, '1'), 'Paga por um destes meios'),
        methods.length ? h('div', { class: 'pay-methods' }, methods) : h('p', { class: 'msg warn' }, 'Os dados de pagamento ainda não foram configurados. Contacta o suporte antes de pagar.')),
      h('div', { class: 'co-step' }, h('h3', {}, h('span', { class: 'num' }, '2'), 'Envia o comprovativo'),
        h('p', { class: 'mut small' }, 'Um print ou PDF do pagamento (até 8 MB). Confirmamos e ativamos o plano; vês o estado em O meu perfil › Subscrição, onde também podes cancelar o pedido.'),
        h('div', { class: 'row' }, upBtn, file), status),
      h('div', { class: 'sheet-actions' }, h('a', { class: 'btn line', href: '#/conta/subscricao', onclick: close }, 'Ver os meus pedidos'), h('button', { class: 'btn', onclick: () => { close(); onDone?.(); } }, 'Concluir')));
  }
  return dlg;
}
