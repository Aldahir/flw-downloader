# Falhas encontradas

Build: 00b35d9 + alterações por gravar · 2026-12-28 · simulador iPhone 16 Plus e API local com base de teste.
S1 segurança/perda de dados · S2 funcionalidade partida · S3 visivelmente errado · S4 cosmético.

### BUG-001: Era possível mudar o email da conta sem a palavra-passe
- Severity: S1
- Flow / case: F02-N1 · Ecrã: Conta e Segurança · `PUT /api/auth/me`
- Passos: com sessão aberta, mudar só o email e guardar.
- Expected: pede a palavra-passe atual. Actual: mudava o email (e com ele a recuperação da conta).
- Evidence: `flw-py/test_api.py`
- Status: corrigido e publicado em 2026-12-28 (ainda sem commit)

### BUG-002: Apagar a conta deixava comprovativos e pedidos de pagamento no servidor
- Severity: S2
- Flow / case: F02-N3 · `DELETE /api/auth/me`
- Passos: pedir um plano com comprovativo e apagar a conta.
- Expected: os dados são apagados. Actual: ficheiro e pedido pendente ficavam.
- Evidence: `flw-py/test_api.py`
- Status: corrigido e publicado em 2026-12-28 (ainda sem commit)

### BUG-003: Pedido mal formado dava erro 500
- Severity: S3
- Flow / case: F01-N3 · rotas POST/PUT
- Passos: enviar um número onde se espera texto.
- Expected: 400 com mensagem. Actual: 500.
- Evidence: `flw-py/test_api.py`
- Status: corrigido e publicado em 2026-12-28 (ainda sem commit)

### BUG-004: Fechar o leitor de vídeo a tocar provocava um erro
- Severity: S3
- Flow / case: F06-H2 · Ecrã: leitor de vídeo
- Passos: abrir um vídeo e voltar enquanto toca.
- Expected: fecha sem erros. Actual: `setState` num ecrã já destruído (`_lifecycleState != defunct`).
- Evidence: passo "leitor de vídeo abre e fecha" de `integration_test/flows_test.dart`
- Status: corrigido (por gravar em commit e instalar no telemóvel)

### BUG-005: "No telemóvel" por cima de ficheiros que só estavam no servidor
- Severity: S3
- Flow / case: F05-H1 · Ecrã: Downloads
- Expected: um título que sirva para os dois casos. Actual: "No telemóvel · 2 itens" sem nada no telemóvel.
- Status: corrigido ("Os teus ficheiros")

### BUG-006: Inglês e francês quase por traduzir
- Severity: S3
- Flow / case: F09-E1 · Ecrãs: quase todos
- Passos: Definições > Idioma > English.
- Expected: ecrã em inglês. Actual: "Transcrição no telemóvel", "Preferir áudio MP3", "Ferramentas" e outros ficam em português.
- Status: aberto. Traduzir tudo ou retirar o seletor de idioma na primeira versão (decisão do dono).

### BUG-007: "Deletar conta" em vez de "Eliminar conta"
- Severity: S4 · Ecrã: Perfil
- Status: corrigido

### BUG-008: Duração aparece como 00:00
- Severity: S4
- Flow / case: F08-H1 · Ecrã: Transcrição (lista de ficheiros)
- Passos: abrir Transcrição com ficheiros sincronizados do servidor.
- Expected: duração real ou nada. Actual: "00:00".
- Status: aberto

## Por verificar (vistos no código, não reproduzidos)

- Repetir uma conversão MP3 falhada deve responder "Este download já não tem link".
- Ficheiros "No servidor" continuam na lista depois de o servidor os apagar (60 min) e deixam de tocar.
- Erro numa playlist não diz quantos itens chegaram a ser adicionados.
- Registo sem confirmação de email nem limite de tentativas; limites de login são por processo.
- O modelo de transcrição (142 MB, Hugging Face) é proposto no primeiro arranque e não está na política de privacidade.
- Prémio de 2 000 Kz: 10 caracteres quaisquer contam como transcrição.
- Envio de ficheiros grandes para conversão MP3 pode ser limitado pelo LiteSpeed.
- Transcrição automática (Whisper) de ficheiros de vídeo.
