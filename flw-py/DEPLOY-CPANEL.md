# Publicar a API no cPanel

Este guia só usa o cPanel no navegador: **não precisa de Terminal**.

## Antes de começar

| Requisito | Onde ver | Se faltar |
|---|---|---|
| "Setup Python App" com Python 3.11 ou mais recente | cPanel > Software | Não é possível neste plano |
| Base de dados MySQL ou MariaDB | cPanel > Databases | Não é possível |
| Domínio ou subdomínio com HTTPS | cPanel > SSL/TLS Status (AutoSSL) | Não publiques sem HTTPS |
| Termos do alojamento | contrato | Muitos proíbem descarregadores de vídeo e podem suspender a conta |

O FFmpeg e o motor JavaScript (deno) são instalados pelo **Run Pip Install** (passo 5).

Um VPS é mais adequado para esta API: faz downloads longos em segundo plano. No alojamento partilhado o
Passenger pode parar o processo quando não há pedidos, e o YouTube costuma bloquear IPs de servidores.

## 1. Criar o pacote (no Mac, dentro de `flw-py`)
    sh deploy/make_package.sh

## 2. Subdomínio e base de dados
1. Cria `api.oteudominio.com` e espera pelo certificado (AutoSSL).
2. MySQL Databases: cria a base, o utilizador e dá-lhe ALL PRIVILEGES nessa base.

## 3. Aplicação Python
Setup Python App > Create Application:
- Python: 3.11 ou mais recente
- Application root: `flw-api` (fora de `public_html`, para ninguém descarregar o `.env`)
- Application URL: `api.oteudominio.com`
- Application startup file: `passenger_wsgi.py`
- Application Entry point: `application`

## 4. Ficheiros
1. No File Manager, carrega `flw-cpanel.zip` para `flw-api` e extrai. Substitui o `passenger_wsgi.py` de exemplo.
2. Carrega `.env.cpanel` (na janela de escolha do Mac, **Cmd+Shift+.** mostra os ficheiros escondidos).
   No File Manager, ativa Settings > **Show Hidden Files**, muda o nome para `.env` e preenche `DB_NAME`,
   `DB_USER`, `DB_PASSWORD` (nomes completos, com o prefixo do cPanel). Em Permissions, põe 600.

## 5. Dependências e arranque
Na página da aplicação, em "Configuration files", escreve `requirements.txt`, carrega em **Run Pip Install**
(demora uns minutos) e depois em **Restart**. As tabelas são criadas no primeiro arranque.

## 6. Verificar
Abre `https://api.oteudominio.com/api/health` no navegador:

| Campo | Deve ser | Se não for |
|---|---|---|
| `database` | `"connected"` | Revê `DB_NAME`, `DB_USER` e `DB_PASSWORD` no `.env` |
| `ffmpeg_ok` | `true` | Ver "Se o FFmpeg não arrancar" |
| `js_ok` | `true` | O YouTube pode falhar. Se o cPanel tiver "Setup Node.js App", cria uma e põe `YTDLP_JS_RUNTIME=node`, ou pede ao suporte |

Os erros ficam em `flw-api/stderr.log` e `flw-api/logs/`, visíveis no File Manager.

## Se o FFmpeg não arrancar
1. Descarrega no Mac uma versão **estática para Linux** de `ffmpeg` e `ffprobe` (a ligação está em ffmpeg.org/download.html).
2. Carrega os dois para `flw-api/bin` e, em Permissions, põe 755.
3. No `.env`: `FFMPEG_LOCATION=/home/OTEUUTILIZADOR/flw-api/bin`. Restart.

Se o alojamento não deixar executar programas, restam duas opções: pedir ao suporte que instale o FFmpeg, ou
mudar para um VPS. Sem FFmpeg a API só entrega vídeos já completos e não faz MP3.

## Aprovar pagamentos
Em Setup Python App, campo **Execute python script**: `admin.py payments` e depois
`admin.py approve-payment FLW-XXXXXX`. Se o teu cPanel não tiver esse campo, diz-me.

## Atualizar a API
Carrega o novo `flw-cpanel.zip`, extrai por cima (o `.env` não é substituído) e carrega em **Restart**.

## 8. Ligar a app (no Mac, dentro da pasta `flw`)
    flutter build apk --release --dart-define=API_URL=https://api.oteudominio.com

Quem já tem a app instalada mantém o endereço antigo: muda-o em Definições.

## Notas
- A base começa vazia. As contas e o histórico do teu Mac não são copiados.
- O utilizador de demonstração não é criado em produção.
- Se o YouTube pedir verificação, é preciso um ficheiro de cookies (`YTDLP_COOKIES` no `.env`).
  Usa uma conta que não te faça falta e nunca o ponhas numa pasta pública.

## Administração

No `.env` do servidor, acrescentar `ADMIN_PASSWORD=` com uma palavra-passe de pelo menos 12 caracteres e
reiniciar a aplicação. O painel fica em `https://<domínio>/admin/`. Sem essa variável responde 404.
Ficheiros envolvidos: `app.py`, `billing.py` e `adminpanel.py`.

## Segredo obrigatório e limites

- O `.env` tem de ter `JWT_SECRET_KEY` com pelo menos 16 caracteres aleatórios; sem isso a API não arranca.
- Registo: 10 contas por hora e por endereço (`REGISTER_MAX_PER_HOUR` para mudar).
- Pedidos até 8 MB; só `/api/convert/mp3` aceita até 1 GB.

## Administração nova (/admin)

Carregar para a pasta da aplicação, mantendo as subpastas:

- `app.py`, `billing.py`, `email_templates.py`, `store.py`, `appapi.py`, `scheduler.py`
- `panel/` (todos os `.py`)
- `templates/` (incluindo `templates/admin/`)
- `static/css/` e `static/js/`

Depois apagar `adminpanel.py` e reiniciar a aplicação.

No `.env`:

- `ADMIN_PASSWORD` (12 ou mais caracteres): é a do proprietário; entra-se com o email vazio.
- `COOKIES_UPLOAD_TOKEN` (32 ou mais caracteres, opcional): para `tools/update_cookies.py`.
- `BACKUP_DIR` (opcional): onde ficam as cópias; por omissão `backups/`, fora das pastas públicas.

Cron Jobs do cPanel, de 5 em 5 minutos (notificações agendadas, emails em fila, cópias):

    cd ~/flw-server && ~/virtualenv/flw-server/3.11/bin/python scheduler.py >> scheduler.log 2>&1

Restaurar uma cópia: extrair o `.tar.gz` e importar `base.sql.gz` no phpMyAdmin (numa base vazia).

Limites: o "tempo real" do dashboard atualiza de 5 em 5 segundos (o Passenger não aceita WebSockets)
e as notificações aparecem dentro da app, sem aviso com a app fechada.

## Versões da app

1. `python3 tools/release.py --bump patch` (ou `minor`) gera os APK em `dist/` e sobe a versão.
2. Em `/admin` > **Versões da app** (só o proprietário): versão, compilação, APK, novidades e **Publicar**.
3. A app pergunta a `/api/app/version` ao arrancar; `/versoes` mostra a descrição e as novidades.

O servidor calcula o SHA-256 e a app só instala se coincidir. Os APK ficam em `releases/` (fora das cópias de
segurança). Antes de distribuir, cria a chave de publicação (`android/key.properties`): o Android só atualiza
por cima se a chave for a mesma.
