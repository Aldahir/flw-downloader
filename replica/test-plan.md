# Plano de testes: FLW Downloader

Build: 00b35d9 + alterações por gravar · Data: 2026-12-28 · Ambiente: simulador iPhone 16 Plus, API local, base de teste.

Como correr:

    DB_NAME=flw_manual_test python app.py                 # em flw-py, noutra janela
    DB_NAME=flw_manual_test DOWNLOAD_DIR=<a mesma> python seed_ui_test.py
    flutter test integration_test -d <simulador> --dart-define=API_URL=http://localhost:1066
    python test_api.py && python test_admin.py && python test_limits.py   # em flw-py
    flutter test

| case | flow | type | steps | expected | auto | result |
| --- | --- | --- | --- | --- | --- | --- |
| F01-H1 | entrada | happy | termos e privacidade | textos abrem | ui | passou |
| F01-H2 | entrada | happy | criar conta, entrar | início | ui | passou |
| F01-N1 | entrada | negative | palavra-passe errada | "Credenciais inválidas" | ui | passou |
| F01-H3 | entrada | happy | pedir código de reposição | pede o código ou avisa do limite | ui | passou |
| F01-N3 | entrada | negative | dados mal formados | 400 | api | passou (BUG-003 corrigido) |
| F02-H1 | conta | happy | mudar nome e email | "Dados atualizados" | ui | passou |
| F02-N1 | conta | negative | mudar email sem palavra-passe | recusado | api, ui | passou (BUG-001 corrigido) |
| F02-N2 | conta | negative | confirmação diferente | aviso | ui | passou |
| F02-H2 | conta | happy | terminar sessão | entrada, sem ecrãs anteriores | ui | passou |
| F02-N3 | conta | negative | eliminar conta | dados apagados | api, ui | passou (BUG-002 corrigido) |
| F02-E1 | conta | edge: outro utilizador | pedir ficheiros alheios | 404 | api | passou |
| F03-H1 | menu | happy | 9 entradas do menu | ecrã certo | ui | passou |
| F04-H1 | início | happy | Gerar QR, Scan QR, seta, Ver tudo | ecrã certo | ui | passou |
| F04-N1 | início | negative | link inválido | mensagem | ui | passou |
| F04-N2 | início | negative | link para rede interna | recusado | api | passou |
| F05-H1 | downloads | happy | filtros, pesquisa | lista filtrada | ui | passou (BUG-005 corrigido) |
| F05-H2 | downloads | happy | gostar, ver depois, baixar, denunciar, converter | cada ação faz o que diz | ui | passou |
| F06-H1 | leitor áudio | happy | todos os botões, mini leitor | sem erros | ui | passou |
| F06-H2 | leitor vídeo | happy | abrir e fechar | sem erros | ui | passou (BUG-004 corrigido) |
| F07-H1 | playlists | happy | criar, mudar nome, juntar, retirar, apagar | lista certa | ui | passou |
| F08-H1 | transcrição | happy | guardar texto curto e válido | aviso, depois guarda | ui | passou (BUG-008 visto) |
| F09-H1 | definições | happy | tema | muda | ui | passou |
| F09-E1 | definições | edge: idioma | escolher inglês | tudo em inglês | ui | falhou (BUG-006) |
| F10-H1 | progresso | happy | separadores | muda | ui | passou |
| F11-H1 | contacto, planos | happy | enviar mensagem, pedir Pro Base | protocolo, pendente | ui | passou |
| F12-H1 | QR | happy | 12 formulários, gerar link | código e botão de partilhar | ui | passou |
| F13-H1 | administração | happy | aprovar, bloquear, limites | ver test_admin.py | api | passou |

## Por testar à mão (não automatizado)

| o quê | porquê |
| --- | --- |
| transferir um link real (YouTube, x.com) com escolha de qualidade | depende de sites externos e dos cookies |
| ler QR pela câmara e por imagem, foto de perfil pela câmara e galeria | precisam de câmara, galeria e permissões |
| partilhar, guardar imagem, QR em lote em ZIP | folhas do sistema |
| widget, ligações externas, som em segundo plano | dependem do Android |
| transcrição automática (Whisper) | descarrega 142 MB |
| chegada dos emails e aprovação de um pagamento real | servidor de produção |
| Android (tudo o que está acima) | esta corrida foi só em iOS |
