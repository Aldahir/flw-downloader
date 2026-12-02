# FLW Downloader — TODO

Esta é a lista única do projecto. O `RESUMO-CONVERSA.md` conta a história; aqui fica só o estado e o que falta. Actualizada em 02/12/2026.

## Decisões de produto
- Backend fica em **Node** (sem migração para Python).
- **É um serviço online**, não uma aplicação local: o servidor tem yt-dlp, FFmpeg e Whisper, e quem visita é tratado como desconhecido. Não há instalação de componentes no navegador de quem visita.
- Windows e Linux: hoje corre em Windows (dois computadores); Linux só quando o fornecedor estiver escolhido.
- **Cada trabalho apaga-se sozinho passada a validade do plano** (gratuito: 60 minutos; Pro: 30-60 dias), para o disco do servidor não encher. O utilizador pode sempre apagar antes disso.
- Limite **global de 20 tarefas em paralelo** no servidor (`MAX_GLOBAL_PARALLEL`); contas Pro só têm prioridade na fila. Quotas por plano em `server/plans.js`.
- Pagamento do Pro **manual** (transferência/Multicaixa, aprovado por um admin em `#/admin`): não há processador automático para Kz.
- **Planos:** Gratuito (5 downloads por dia, só 1 acima de 720p); Pro Base 4 000 Kz, Pro Plus 7 000 Kz, Pro Max 10 000 Kz, por 30 dias, sem renovação automática.
- **Commits só quando o utilizador os pede.**
- **CSS:** uma regra única para o espaço entre título e texto, secções a toda a largura, estilos partilhados e cartões de plano só em `plan-card.js`. Um teste impede voltar a duplicá-los.

## Concluído

### Base
- [x] Persistência dos jobs em disco; fila com limite de paralelismo e posição na fila; cancelar e apagar tarefas
- [x] Mensagens de erro em linguagem simples, sem mostrar pastas do servidor
- [x] Playlists (testadas com uma playlist real, limite de vídeos à escolha)
- [x] Progresso com velocidade, tempo em falta e tamanho
- [x] Escolha do modelo Whisper (tiny, base, small, medium, large-v3-turbo); tradução para inglês; legendas palavra a palavra (karaoke) com estilos no Remotion
- [x] Nova interface em componentes (menu, filtro por plataforma, rodapé), histórico separado das ferramentas
- [x] **MySQL:** migrações 001 a 010, `npm run db:setup/status`
- [x] Testes automáticos (`node:test`, 149) e verificação e2e
- [x] **CI no GitHub Actions** (`.github/workflows/ci.yml`): MySQL 8 como serviço, `npm ci` + `npm test` em cada push/PR

### Ferramentas
- [x] Leitor de vídeo com xgplayer, em português, com codecs (FFmpeg WebAssembly) e conversão no navegador; botões Legendas, Transcrever, Editar e Qualidade (Pro); legendas só gravadas no vídeo depois de revistas e aprovadas
- [x] Gerador de códigos QR no navegador (texto, link, SMS, chamada, email, vCard, Wi-Fi, WhatsApp, evento, localização, áudio/vídeo)
- [x] Leitor de códigos QR: pela câmara, de uma imagem ou de um PDF, com acção pronta
- [x] Lote de códigos QR (modelo com `{n}`, até 1000) em ZIP (PNG ou SVG) com manifesto CSV
- [x] QR dinâmicos (`/q/<código>`): mudar destino, pausar, leituras por dia, aparelho, sistema, navegador, país e cidade (IP → local offline, IP não guardado)
- [x] API pública `/api/v1` (QR e vídeos) com chaves (guardadas só em hash), quota diária, erros claros, documentação e OpenAPI (`/api/v1/openapi.json`)
- [x] Secções da home e página da API

### Contas, privacidade e ciclo de vida
- [x] Conta com sessão por cookie; perfil com foto (recorte antes de enviar), dados pessoais opcionais, definições, subscrição e segurança (sessões, actividade de entrada)
- [x] **Activação de conta** por código de 6 dígitos (5 tentativas, 30 minutos, um pedido por minuto); contas por activar apagadas ao fim de 7 dias
- [x] **Recuperação de palavra-passe** por código (email ou SMS, configurável) e bloqueio temporário depois de entradas falhadas
- [x] **Exportar os meus dados** (ZIP) e **apagar a conta**, com confirmação da palavra-passe
- [x] Endereços IP guardados só como hash; sem conta, cada pessoa só vê os seus downloads; opção de guardar e apagar do servidor
- [x] **Fim do plano:** 30 dias, não renova sozinho, volta ao gratuito com aviso; renovar acrescenta dias

### Planos, pagamentos e emails
- [x] **Armazenamento por plano:** quota (1/5/15/30 GB) e validade; acima da quota o novo download é recusado, com ligação para os planos
- [x] **Planos Pro em Kz** e pacotes de armazenamento extra (+5/15/30 GB: 1 500, 3 500, 6 000 Kz); fila com prioridade para contas Pro
- [x] Página de Preços (cartões, comparação, como pagar, perguntas frequentes) e checkout com resumo, termos, instruções e comprovativo
- [x] **Pagamento manual:** pedido com referência, comprovativo, aprovação ou rejeição por um admin (`ADMIN_EMAILS`) em `#/admin`
- [x] **41 modelos de email** (`server/email-templates.js`) com fila em `mail_log`, sem envios repetidos; pré-visualização com `npm run emails:preview`
- [x] Aviso de armazenamento (a 75% e a 100%, no máximo uma vez por semana) e aviso ao admin de novos comprovativos
- [x] **Contacto** (reclamação, sugestão, devolução), anúncios (política, novos planos, dados de pagamento) e saudações (Natal, Ano Novo, aniversário, só a quem as pediu)
- [x] Newsletter no rodapé e nas definições; páginas legais (Termos, Privacidade, Reembolsos)

### Serviço online e segurança
- [x] Links recusados se apontarem para o próprio servidor ou redes privadas (`server/safe-url.js`)
- [x] Cookies do navegador para vídeos com login **removidos** (a coluna `cookies_browser` ficou na base de dados, sem uso)
- [x] Descarregar modelos Whisper e separadores Modelos e Componentes só para administradores
- [x] `/api/health` só diz se cada ferramenta existe (a fila só aos admins); erros sem pastas do servidor
- [x] Com `PUBLIC_URL` em https: cookies seguros e HSTS
- [x] Repositório no GitHub; PR #1 aberto no ramo `fix/windows-env-and-tests`

## Por fazer

### Já (segurança e operação)
- [ ] **Router:** apagar as regras 80, 443 e 9443, desligar a administração remota e o UPnP, mudar a senha (do documento: a administração responde no endereço público)
- [ ] Confirmar o fecho do site a partir da internet (dados móveis)
- [ ] **Syncthing:** confirmar o que partilha; `.env`, `downloads` e `uploads` não podem viajar. Se viajaram para um aparelho que não controlas, mudar as senhas
- [ ] **SMTP:** configurar `SMTP_URL` e `MAIL_FROM`. Sem isso as contas ficam activas sem prova de email e não há recuperação de palavra-passe real
- [ ] Tratar o pedido de pagamento pendente em `#/admin`
- [ ] **Backups** automáticos da base de dados (o diário está desactivado) e decidir onde os guardar
- [ ] **Disco E: quase cheio:** libertar espaço, limite global de disco e alerta
- [ ] **`npm audit`:** 12 vulnerabilidades (8 críticas). Ver quais são de produção (o Remotion está fixo na 4.0.250) e actualizar com os testes a seguir; sem `--force` às cegas

### Antes de lançar
- [ ] **Alojamento (Angoweb):** perguntar por escrito se aceitam um site de download de vídeos, o IVA, onde fica o servidor e se há backups; depois escolher plano e domínio
- [ ] Testar o yt-dlp a partir do IP do servidor (o YouTube bloqueia muitas vezes servidores)
- [ ] Domínio: `PUBLIC_URL=https://…`, `server_name` do Nginx e certificado; decidir o `PUBLIC_URL` enquanto o site estiver só na rede local
- [ ] Dados reais de pagamento (`PAYMENT_*`) e da empresa (`COMPANY_*`), sem inventar
- [ ] Revisão jurídica de Termos, Privacidade e Reembolsos, e política de direitos de autor para o download de vídeos
- [ ] Firewall em produção contra redireccionamentos e DNS rebinding
- [ ] Testar uma transcrição em português e um download do YouTube pela página
- [ ] Investigar a análise de link que demorou 65 segundos; pôr um limite de tempo e uma mensagem clara
- [ ] Testar e ajustar em Linux; preparar o instalador (Docker, Nginx com HTTPS, backups, guia) quando o fornecedor estiver escolhido
- [ ] Confirmar as quotas dos planos Plus e Max, a validade do Max e os preços do espaço extra
- [ ] Confirmar as afirmações sobre o mercado no documento de descrição do projecto
- [ ] Levar o cartão partilhado e a limpeza do CSS ao computador que serve o site (ainda por fazer: `web/js/components/plan-card.js` não existe em nenhum ramo)
- [ ] Juntar o PR #1 ao ramo principal
- [ ] Decidir se o Honeygain e o Syncthing voltam a arrancar com o Windows
- [ ] Decidir se a newsletter fica só no rodapé

### Depois
- [ ] Webhook quando um download termina, em vez de consultar o estado (a mais útil, se a API for vendida)
- [ ] Painel de utilização, CORS e detecção de abuso da API
- [ ] QR: mais padrões e marcadores, gradientes, molduras com balão/telemóvel e histórico de códigos criados
- [ ] Processador de pagamento automático para Kz (Multicaixa Express/EMIS), se houver volume que justifique
- [ ] Migrar vídeos e fotos para S3/R2 (por agora é o disco do servidor, com quota e validade)
- [ ] Extensão de browser (baixa prioridade)

## Decisões em aberto
- Onde alojar e como limitar abusos do download de vídeos (direitos de autor, termos dos sites)
- Onde guardar os backups da base de dados em produção
- Quando preparar o instalador para Linux

## Ideias
- SDKs pequenos (npm e pip) e colecção Postman/OpenAPI da API
- URL de ficheiro temporário assinado
- QR com «estado» público: página de leituras sem conta
- Modo equipa: várias pessoas partilham chaves e histórico
- Marca de água e legenda automática em lote (pasta vigiada)
- Extrair só o áudio com capítulos; cortar o vídeo por tempo
- Agendar downloads para a noite (fila agendada)
- Gerador de QR para cartões de visita em PDF pronto a imprimir
- Pré-visualização do QR em contexto (cartaz, cartão, t-shirt) e aviso de links suspeitos ao ler um QR
- Exportar legendas em vários idiomas
