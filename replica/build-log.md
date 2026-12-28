# Registo

## 2026-12-28: revisão do backend (flw-py)

Sem recon.md nem architecture.md: a app já existe, por isso nada foi reconstruído.

Bem: chaves revogáveis na base, dados separados por utilizador, links para a rede interna recusados
no pedido inicial, códigos de reposição com validade e limite de tentativas, conta demo desligada por omissão.

Reforçado e publicado em 2026-12-28 (testes em flw-py/test_api.py):

1. Registo limitado a 10 contas por hora e por endereço.
2. Pedidos até 8 MB; só a conversão aceita até 1 GB.
3. A API recusa arrancar sem um JWT_SECRET_KEY com 16 ou mais caracteres.

Cópias no servidor: app-antes-reforco.py e billing-antes-reforco.py.

Por fazer:

- Confirmar que o servidor vê o endereço real de cada cliente (o limite de registo depende disso).
- No cPanel, os limites de login e de reposição contam por processo, não no total.
- app.py tem mais de 2000 linhas; dividir em módulos muda a estrutura.
- Registos de produção de 2026-12-28: o YouTube pede "Sign in to confirm you're not a bot"
  (cookies a renovar); Spotify é recusado por DRM.
