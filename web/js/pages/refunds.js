import { h } from '../lib/dom.js';
import { S, P, UL, LegalHead, UPDATED, Company, contactLine, backToPrices } from './legal-common.js';

// Cancellation and refund policy. DRAFT matching how payments work today (manual approval, no automatic
// renewal): confirm the refund rules with a lawyer and the business before publishing.
export function RefundsPage() {
  return h('div', { class: 'wrap terms', style: 'padding-bottom:56px' },
    LegalHead('Cancelamento e reembolso', UPDATED, 'Como cancelar um pedido, o que acontece depois de pagares e quando há reembolso.'),
    S('r-antes', '1. Antes de pagares',
      UL('No checkout vês o resumo e decides se continuas. Nada é cobrado sem confirmares.', 'Depois de confirmares, o pedido fica “por aprovar”. Podes cancelá-lo em O meu perfil › Subscrição, sem custos, enquanto não for aprovado.')),
    S('r-depois', '2. Depois de pagares',
      UL('O plano é ativado quando confirmamos o comprovativo e dura 30 dias.', 'Os planos não renovam sozinhos: não há cobranças futuras nem nada para cancelar no fim do período.',
        'Se o pagamento for rejeitado (comprovativo ilegível, valor ou referência errados), dizemos-te porquê e podes enviar um novo pedido.')),
    S('r-reembolso', '3. Reembolsos',
      UL('Se pagaste e o plano não foi ativado, ou pagaste a mais ou em duplicado, devolvemos a diferença.', 'Se o serviço ficar indisponível por causa nossa durante uma parte relevante do período pago, analisamos um reembolso proporcional.',
        'Depois de ativado, um plano usado normalmente não é reembolsável a meio do período.', 'Os reembolsos são feitos pelo mesmo meio do pagamento (transferência para o IBAN que indicares).'),
      P('Para pedir um reembolso, contacta ', contactLine(), ' com o código do pedido e o comprovativo. Respondemos no prazo máximo de 10 dias úteis.')),
    S('r-direitos', '4. Os teus direitos', P('Esta política não limita os direitos que a legislação angolana de defesa do consumidor (Lei n.º 15/03, de 22 de julho) te confere.')),
    Company('r-quem'), backToPrices());
}
