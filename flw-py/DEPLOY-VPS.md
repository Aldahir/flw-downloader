# Instalar a API num VPS

## 1. O servidor
- **Ubuntu 24.04 LTS**, 2 vCPU, 4 GB de RAM (mínimo 2 GB), 40 GB de disco ou mais.
- Confirme que o fornecedor **permite descarregar vídeos**; muitos proíbem.
- O YouTube bloqueia por vezes endereços de centros de dados. Teste um download antes de pagar um ano.
- Portas abertas: 22 (SSH), 80 e 443.

## 2. DNS
No cPanel > Zone Editor, mude o registo **A** de `api.twoceansmining.ao` para o IP do VPS.
Mexa só nesse registo: o site e o email usam os outros.

## 3. Enviar os ficheiros (no Mac)
Substitua `IP` pelo endereço do VPS (e `root` se o utilizador for outro).

```bash
cd /Users/fantastico/development/flw && scp flw-py/flw-vps.zip flw-base-cpanel.sql root@IP:
```

## 4. Instalar (no VPS)
```bash
ssh root@IP
```
```bash
apt-get update && apt-get install -y unzip && unzip -o flw-vps.zip
```
```bash
sudo DOMAIN=api.twoceansmining.ao bash flw-vps/install.sh flw-base-cpanel.sql
```
No fim aparece o estado da API, com `ffmpeg_ok` e `js_ok` a `true`.
Depois apague a cópia da base, que tem os dados das contas:
```bash
rm flw-base-cpanel.sql
```

## 5. HTTPS (quando o DNS já apontar para o VPS)
```bash
sudo certbot --nginx -d api.twoceansmining.ao --redirect
```
O certbot pede o seu email e que aceite os termos. A renovação é automática.
Abra `https://api.twoceansmining.ao/api/health` para confirmar.

## 6. A app
Em Definições, mude o endereço para `https://api.twoceansmining.ao`, ou gere um APK novo:
```bash
flutter build apk --release --dart-define=API_URL=https://api.twoceansmining.ao
```

## Manutenção
| Para | Comando no VPS |
|---|---|
| Ver o estado | `systemctl status flw-api` |
| Ver os erros | `journalctl -u flw-api -n 100` |
| Editar a configuração (email, pagamentos) | `nano /opt/flw/.env` e `systemctl restart flw-api` |
| Actualizar o yt-dlp (quando os downloads falharem) | `/opt/flw/.venv/bin/pip install -U yt-dlp yt-dlp-ejs && systemctl restart flw-api` |
| Pagamentos pendentes | `cd /opt/flw && sudo -u flw .venv/bin/python admin.py payments` |

Para actualizar a API, repita os passos 3 e 4 sem o ficheiro SQL. A configuração e as contas ficam.
