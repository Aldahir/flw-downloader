# Conformidade: desempenho, privacidade e legislação

Estado de cada diretriz do documento *“Mega Prompt: Otimização de Performance, Privacidade e Conformidade Legal”*, em 27/11/2026.

Legenda: ✅ feito · 🟡 feito o que é possível aqui; o resto depende de produção ou de ti · ⛔ não se aplica a este projeto.

## Parte 1: Desempenho

### Interface (UI)

| # | Diretriz | Estado | Onde / como |
|---|---|---|---|
| 1 | Skeletons de carregamento | ✅ | Skeleton logo no HTML (`web/index.html`), ao mudar de página (`main.js`), nos separadores de Ferramentas, em Preços, Subscrição, QR e Admin (`web/js/lib/skeleton.js`). Respeita `prefers-reduced-motion`. |
| 2 | Imagens WebP/AVIF | ✅ | Fotos de perfil convertidas para WebP ≤ 120 KB (`server/avatar.js`). Ícones e logótipos em SVG. As miniaturas vêm das plataformas no formato delas (não são nossas). |
| 3 | Lazy loading de imagens | ✅ | `loading="lazy"` e `decoding="async"` em logótipos, avatares e miniaturas, com largura e altura definidas. |
| 4 | Atualizar a UI sem esperar o servidor | ✅ | Apagar um trabalho e cancelar um pedido de pagamento são otimistas, e repõem o estado se o servidor recusar (`jobs-sync.js`, `account-subscription.js`). |
| 5 | Evitar re-renders | ✅ | O cabeçalho só redesenha quando muda o número de downloads ativos. A lista de downloads só atualiza as linhas que mudaram. Ao editar legendas, a lista não é redesenhada. |
| 6 | Virtualizar listas longas | ✅ | Histórico em blocos de 40 com `IntersectionObserver`, mais páginas do servidor a pedido. Editor de legendas em blocos de 150 linhas. |
| 7 | Dividir o JS por página | ✅ | Cada página e cada ferramenta é um `import()` dinâmico (`main.js`, `pages/tools.js`). O xgplayer, o FFmpeg, o pdf.js e o JSZip só carregam quando são usados. |
| 8 | Renderizar no servidor | 🟡 | O servidor injeta no HTML a sessão, o plano, os limites e os trabalhos (`<script id="boot">`), por isso o primeiro ecrã não espera por pedidos à API. A UI continua a ser desenhada no navegador (a app não tem passo de build). |
| 9 | Scripts de terceiros depois do carregamento | ✅ | Não há scripts de terceiros: tudo é servido pelo próprio servidor e a CSP proíbe scripts externos. |
| 10 | Fontes locais com poucos pesos | ✅ | Só fontes do sistema (`--font` em `tokens.css`): zero downloads de fontes. |
| 11 | Cache de ficheiros estáticos | ✅ | Ícones e bibliotecas (`/assets`, `/vendor`) com `max-age=7 dias`. O código da app usa `no-cache` + ETag (revalida com 304; atualizações chegam logo). HTML com `no-store`, porque traz dados da sessão. |
| 12 | “A última instrução garante que os testes locais rodem perfeitamente” | ✅ | `npm test`: 112 testes passam localmente (incluem `test/compliance.test.js`). |

### API

| # | Diretriz | Estado | Onde / como |
|---|---|---|---|
| 13 | Debounce na pesquisa | ✅ | Pesquisa do Histórico com 250 ms (`lib/skeleton.js › debounce`). |
| 14 | Evitar chamadas duplicadas | ✅ | GETs idênticos em curso partilham o mesmo pedido (`lib/api.js`). Os botões de ação ficam desativados enquanto esperam. |
| 15 | Paginar resultados extensos | ✅ | `/api/jobs?limit=&before=` com cabeçalho `X-Has-More`; `/api/me/history` paginado; admin limitado a 200; inícios de sessão a 20. |
| 16 | Timeout em APIs externas | ✅ | yt-dlp `/api/info`: 90 s (`run.js › timeoutMs`). Download de modelos: 30 s para responder, 60 s sem dados. SMTP: 10/10/20 s. Nginx `proxy_connect_timeout` 10 s. |
| 17 | Pedidos independentes em paralelo | ✅ | Arranque, Subscrição, Segurança, exportação de dados e checkout usam `Promise.all`. |
| 18 | Transmitir a resposta da IA token a token | ✅ | A transcrição Whisper envia cada frase reconhecida por SSE enquanto corre (“Ao vivo”, `job.partial`). |
| 19 | Tarefas lentas em filas | ✅ | Downloads, transcrições e legendas correm numa fila com prioridade Pro (`server/jobs.js`). |
| 20 | Compressão Brotli ou Gzip | ✅ | Gzip no Nginx (HTML, CSS, JS, JSON, SVG, WASM). O Brotli precisa do módulo `ngx_brotli`, que não existe no Nginx para Windows; em Linux, basta acrescentá-lo. |

### Base de dados

| # | Diretriz | Estado | Onde / como |
|---|---|---|---|
| 21 | Corrigir consultas N+1 | ✅ | A lista de QR fazia 2 subconsultas por código; agora é um único `LEFT JOIN ... GROUP BY` (testado). |
| 22 | Índices para consultas frequentes | ✅ | Migração `006`: subscrição atual, limpeza por data (`mail_log`, `login_events`, `qr_scans`) e email no `mail_log`. As restantes já tinham índice. |
| 23 | Só as colunas necessárias | ✅ | Todos os `SELECT *` foram substituídos por listas de colunas (`auth.js`, `payments.js`, `qr-dynamic.js`). |
| 24 | Pool de ligações | ✅ | `mysql2` com pool de 10 ligações (`server/db.js`). |
| 25 | Cache em Redis | 🟡 | Cache de leitura (subscrição/plano, 30 s, invalidada ao aprovar pagamentos) em `server/cache.js`. Usa Redis se definires `REDIS_URL` e instalares `redis` (`npm i redis`); sem isso, usa memória. Não instalei um servidor Redis: não há versão oficial para Windows (em produção Linux: `apt install redis-server`). |
| 26 | Servidor perto da base de dados | ✅ | App e MySQL estão na mesma máquina (127.0.0.1). Em produção, coloca-os na mesma região ou rede. |

### Entrega e monitorização

| # | Diretriz | Estado | Onde / como |
|---|---|---|---|
| 27 | Estáticos via CDN | 🟡 | Os cabeçalhos de cache já estão prontos para uma CDN (por exemplo Cloudflare à frente do Nginx). Não há CDN numa instalação local. |
| 28 | Várias instâncias | 🟡 | O `upstream` do Nginx está preparado. Mas a fila de trabalhos, o SSE e os ficheiros vivem no processo e no disco: **hoje só deve correr uma instância**. Para escalar é preciso mover a fila para Redis/BullMQ e os ficheiros para armazenamento partilhado (S3 ou similar). |
| 29 | Remover dependências não usadas | ✅ | Auditadas: todas em uso. O `xgplayer-subtitles` foi removido. O `axe-core` é só de desenvolvimento. |
| 30 | Rastrear pedidos lentos (OpenTelemetry) | 🟡 | Cabeçalho `Server-Timing` em todas as respostas, registo de pedidos acima de `SLOW_REQUEST_MS` e `/api/admin/slow` (`server/observability.js`). No Nginx: `rt=`/`urt=` no `access.log`. Não juntei o SDK OpenTelemetry (precisa de um coletor). |
| 31 | Testar em aparelhos reais com rede lenta | 🟡 | Testado em ecrã de telemóvel (375 px) no navegador. Os skeletons e o arranque sem pedidos à API ajudam em redes lentas. **Falta testar num telemóvel real com 3G**: isso tens de fazer tu. |

## Parte 2: Privacidade e legislação

| Diretriz | Estado | Onde / como |
|---|---|---|
| Política de Privacidade | ✅ rascunho | `#/privacidade`: dados, finalidades, fundamentos, prazos, partilha, cookies, direitos (Lei 22/11) e APD. |
| Termos de Uso | ✅ rascunho | `#/termos`, com os limites do plano gratuito. |
| Aviso de cookies | ✅ | Aviso informativo (`cookie-notice.js`). Só há armazenamento essencial (sessão, tema), por isso não é preciso pedir consentimento. Reabre-se no rodapé, em “Cookies”. |
| Política de reembolso/cancelamento | ✅ rascunho | `#/reembolsos`. |
| Minimização de dados | ✅ | Deixámos de pedir género, ano de nascimento e localização (não eram usados). O telefone é opcional e tem a finalidade explicada. Quem já tinha esses dados vê um botão para os apagar. |
| Direito ao esquecimento | 🟡 | Apagar a conta remove os dados em cascata, e agora também o email da newsletter e do registo de emails (testado). Há exportação dos dados em JSON (acesso/portabilidade). |
| Prazos de conservação | ✅ | Limpeza diária automática (`server/retention.js`): inícios de sessão e emails ao fim de 12 meses, contadores ao fim de 30 dias, leituras de QR ao fim de 24 meses, sessões expiradas. |
| Mapear as leis angolanas | ✅ | `docs/legislacao-angolana.md`. |
| Auditar a análise de visitas | ✅ | Não existe nenhuma ferramenta de análise. |
| Scripts de rastreio e marketing | ✅ | Nenhum. A CSP impede que sejam carregados. |
| Segurança das integrações | ✅ | Ver “Segurança” abaixo. |
| Auditoria de acessibilidade | 🟡 | axe-core (WCAG 2.0/2.1 A e AA): todas as páginas públicas no tema claro, 12 no escuro (as de contraste duvidoso repetidas sem animações), páginas da conta e checkout no claro. As violações encontradas foram corrigidas; a última (nome das barras de progresso na Subscrição) não foi medida de novo. O axe não deteta tudo: falta um teste com leitor de ecrã. |
| Texto alternativo nas imagens | ✅ | Logótipos decorativos com `alt=""`, miniaturas e QR com descrição. |
| Contraste de cores | ✅ | axe: 0 problemas de contraste nas páginas auditadas (ver acima). |
| Navegação por teclado | ✅ | Link “Saltar para o conteúdo”, foco visível em todos os elementos, nenhum `tabindex` positivo, menus fecham com Esc, botões do leitor acessíveis por Enter/Espaço. |
| Simplificar botões e interações | ✅ | Os quatro botões do leitor juntam-se num só em ecrãs pequenos. Botões com nome acessível. Ações perigosas pedem confirmação. |
| Depoimentos falsos e promessas sem base | ✅ | Não havia depoimentos. Corrigi quatro promessas que deixaram de ser verdade: “nada é apagado sozinho”, “até 5 downloads em simultâneo” (não era aplicado), QR dinâmicos “em preparação” (já existem) e “os dados nunca saem do teu computador”. |
| Direitos de autor das imagens | ✅ | Ícones Lucide (ISC) e SVG Logos (CC0), créditos em `web/assets/icons/icons-credits.json` e no rodapé. Os logótipos das plataformas servem só para identificar a origem dos vídeos (nota no rodapé). As miniaturas pertencem às plataformas e não são guardadas. |
| Dados legais da empresa | 🟡 **falta preencher** | Aparecem no rodapé, nos Termos, na Privacidade e nos Reembolsos assim que preencheres `COMPANY_NAME`, `COMPANY_NIF`, `COMPANY_ADDRESS`, `COMPANY_EMAIL` e `COMPANY_PHONE` no `.env`. Não inventei nenhum. |

## Segurança (integrações e servidor)

- **Cabeçalhos** (`server/security.js`): CSP sem scripts externos nem inline, `frame-ancestors 'none'`, `nosniff`, `Referrer-Policy`, `X-Frame-Options`, `Permissions-Policy` (câmara só para o leitor de QR) e `Cross-Origin-Opener-Policy`.
- **Corrigido: `/files/...` era público.** Qualquer pessoa que soubesse o id de 8 caracteres de um trabalho descarregava os ficheiros (e o `job.json`) de outra conta. Agora só o dono tem acesso, por lista fechada de ficheiros do trabalho (resiste a `..`, `%2F` e variantes); o `job.json` nunca é servido. Exceção: pedidos diretos à porta da app em 127.0.0.1 sem `X-Forwarded-For` (o Remotion), por isso qualquer proxy à frente tem de enviar esse cabeçalho.
- **Corrigido: comprovativos de pagamento eram públicos** em `/uploads/payment-proofs/`. Agora só o dono e os administradores lhes acedem, com `no-store`.
- Já existiam: palavras-passe com scrypt, sessão em cookie HttpOnly, limite de tentativas de início de sessão, verificação de origem em todos os pedidos de escrita, `spawn` sem shell, IP guardado só como HMAC e utilizador MySQL só com acesso às bases da app.
- **Integrações externas:** yt-dlp (contacta as plataformas, com timeout), Hugging Face (modelos, com timeout), SMTP (opcional, com timeouts), miniaturas das plataformas (com `referrerPolicy: no-referrer`). Não há outras integrações.

## Pendentes conhecidos (texto e código ainda não coincidem)

- **Registos de pagamento:** a Privacidade diz que se conservam depois de apagar a conta, mas hoje são apagados em cascata; e o ficheiro do comprovativo em `uploads/payment-proofs/` fica no disco. Decidir a regra (obrigação fiscal) e alinhar.
- **IP:** a app só guarda o HMAC, mas o `access.log` do Nginx regista o IP. Remover `$remote_addr` do formato ou declará-lo na Privacidade.

## O que fica do teu lado

1. Preencher `COMPANY_*` no `.env` (identidade legal da empresa).
2. Pedir a revisão dos rascunhos de Termos, Privacidade e Reembolsos por um jurista, e confirmar as regras de reembolso.
3. Verificar a obrigação de notificar o tratamento de dados à **APD** (ver `docs/legislacao-angolana.md`).
4. Em produção: HTTPS, CDN, e Redis se quiseres cache partilhada.
5. Testar num telemóvel real com rede lenta.
