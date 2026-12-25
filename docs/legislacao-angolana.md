# Legislação angolana aplicável (mapa inicial)

> **Atenção:** levantamento técnico para orientar a conversa com um jurista. Não é aconselhamento jurídico. Confirma a versão em vigor de cada diploma e as regulamentações posteriores.

| Diploma | O que regula | Como afeta o FLW Downloader | Estado na app |
|---|---|---|---|
| **Lei n.º 22/11, de 17 de junho**, Lei da Proteção de Dados Pessoais | Tratamento de dados pessoais, direitos dos titulares, notificação/autorização junto da APD, transferências internacionais | Contas, sessões, histórico, pagamentos, leituras de QR | Política de privacidade, minimização, prazos de conservação, exportação e apagamento. **Falta:** confirmar com a **APD (Agência de Proteção de Dados)** se o tratamento tem de ser notificado ou autorizado antes de publicar. |
| **Lei n.º 23/11, de 20 de junho**, Comunicações Eletrónicas e Serviços da Sociedade da Informação | Prestadores de serviços online, informação obrigatória ao utilizador, comunicações comerciais | Identificação do prestador, newsletter | Os dados da empresa aparecem quando preencheres `COMPANY_*`. A newsletter é opcional e pode ser cancelada. |
| **Lei n.º 7/17, de 16 de fevereiro**, Proteção das Redes e Sistemas Informáticos | Segurança das redes e sistemas, incidentes | Segurança do servidor e dos dados | Cabeçalhos de segurança, controlo de acesso aos ficheiros, scrypt, sessões HttpOnly. **Falta:** plano de resposta a incidentes. |
| **Lei n.º 15/03, de 22 de julho**, Lei de Defesa do Consumidor | Informação clara, preços, cláusulas, reclamações | Preços, planos Pro, limites, reembolsos | Preços em Kz, checkout com resumo e confirmação, Termos e Reembolsos. **Falta:** livro de reclamações (físico ou eletrónico, conforme se aplique). |
| **Lei n.º 15/14, de 31 de julho**, Direitos de Autor e Direitos Conexos | Proteção de obras e utilizações permitidas | Descarregar vídeos de terceiros | Os Termos (secção 8) proíbem descarregar sem direito. Recomenda-se rever com jurista o risco do serviço de download em si. |
| **Lei n.º 40/20, de 16 de dezembro**, Lei do Sistema de Pagamentos de Angola | Serviços e instrumentos de pagamento, BNA | Recebimento por Multicaixa (referência) e IBAN | A app só mostra dados de pagamento e regista comprovativos: não guarda nem processa dinheiro. Se mais tarde ligares um gateway (EMIS), confirma os requisitos do BNA. |
| **Código do IVA (Lei n.º 7/19)** e legislação de faturação | Faturação e IVA | Venda dos planos Pro | **Falta:** emitir fatura ou fatura-recibo com software certificado pela AGT para cada pagamento aprovado. |
| **Código Penal (Lei n.º 38/20)**, crimes informáticos | Acesso ilegítimo, dados | Proteção contra abusos | Registo de inícios de sessão, limite de tentativas. |

## Próximos passos sugeridos
1. Validar este mapa com um jurista angolano.
2. Tratar da notificação ou autorização na APD, se for exigida.
3. Pôr em prática a faturação certificada AGT para os planos pagos.
4. Escrever um procedimento simples de resposta a incidentes de segurança e de violação de dados.
