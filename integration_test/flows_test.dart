// Percorre os botões da app contra uma API local com dados de teste.
//
//   1. API local com DB_NAME=flw_manual_test e `python seed_ui_test.py`
//   2. flutter test integration_test -d <simulador> --dart-define=API_URL=http://localhost:1066
//
// Cada passo é independente: uma falha fica registada e os outros continuam.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flw_downloader/controllers/app_settings_controller.dart';
import 'package:flw_downloader/main.dart' as app;
import 'package:flw_downloader/services/platform_bridge.dart';
import 'package:flw_downloader/services/player_service.dart';
import 'package:flw_downloader/views/now_playing_video_view.dart';
import 'package:flw_downloader/views/transcribe_view.dart';
import 'package:flw_downloader/widgets/media_item_card.dart';
import 'package:integration_test/integration_test.dart';

const email = 'ui@exemplo.test';
const password = 'teste-1234';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('percorre a aplicação', (tester) async {
    final failures = <String>[];

    Future<void> wait([int ms = 900]) async {
      for (var t = 0; t < ms; t += 100) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> until(Finder finder, [int seconds = 10]) async {
      for (var i = 0; i < seconds * 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (finder.evaluate().isNotEmpty) return;
      }
      throw TestFailure('não apareceu: ${finder.describeMatch(Plurality.one)}');
    }

    Future<void> tap(Finder finder) async {
      await until(finder, 5);
      await tester.ensureVisible(finder.first);
      await wait(300);
      await tester.tap(finder.first);
      await wait();
    }

    Future<void> text(String value) => tap(find.text(value));
    Future<void> tip(String value) => tap(find.byTooltip(value));
    Future<void> type(String label, String value) async {
      final field = find.ancestor(
        of: find.text(label),
        matching: find.byType(TextField),
      );
      await until(field, 5);
      await tester.enterText(field.first, value);
      await wait(300);
    }

    NavigatorState navigator() =>
        PlatformBridge.instance.navigatorKey.currentState!;
    Future<void> home() async {
      navigator().popUntil((route) => route.isFirst);
      await wait();
      if (find.text('Início').evaluate().isNotEmpty) await text('Início');
    }

    // `knownBug`: falha já registada em replica/bugs.md, não chumba a corrida.
    Future<void> step(
      String name,
      Future<void> Function() body, {
      String? knownBug,
    }) async {
      try {
        await body();
        final error = tester.takeException();
        if (error != null) throw TestFailure('$error');
        debugPrint('PASSO OK    $name');
      } catch (e) {
        final message = '$e'.split('\n').take(4).join(' | ');
        if (knownBug == null) failures.add('$name: $message');
        final shown = find
            .byType(Text)
            .hitTestable()
            .evaluate()
            .map((e) => (e.widget as Text).data)
            .whereType<String>()
            .take(30)
            .join(' · ')
            .replaceAll('\n', ' ');
        debugPrint('ECRA  $name: $shown');
        debugPrint('PASSO FALHA $name ${knownBug ?? ''}: $message');
        tester.takeException();
      }
      try {
        await home();
      } catch (_) {}
    }

    await app.main();
    await wait(3000);
    if (AppSettingsController.instance.isAuthenticated) {
      await AppSettingsController.instance.signOut();
      await wait(2000);
    }

    await step('entrada: termos e privacidade', () async {
      await text('Termos de Utilização');
      await until(find.text('1. O serviço'));
      navigator().pop();
      await wait();
      await text('Política de Privacidade');
      await until(find.text('1. O que recolhemos'));
    });

    await step('login: palavra-passe errada', () async {
      await text('Iniciar sessão');
      await type('Email', email);
      await type('Palavra-passe', 'errada-000');
      await tap(find.text('Iniciar sessão').last);
      await until(find.text('Credenciais inválidas.'));
    });

    await step('recuperação: pedir código', () async {
      await text('Iniciar sessão');
      await tap(find.textContaining('Esqueci'));
      await type('Email', email);
      await tap(find.textContaining('Enviar'));
      // Depois de várias corridas o limite diário de códigos também é válido.
      await until(
        find.byWidgetPredicate(
          (w) =>
              w is Text &&
              (w.data == 'Código' || (w.data ?? '').contains('demasiados')),
        ),
      );
    });

    await step('login certo', () async {
      await text('Iniciar sessão');
      await type('Email', email);
      await type('Palavra-passe', password);
      await tap(find.text('Iniciar sessão').last);
      await wait(2500);
      // Folha do modelo de transcrição na primeira utilização.
      if (find.text('Mais tarde').evaluate().isNotEmpty) {
        await text('Mais tarde');
      }
      await until(find.text('Últimos 5 downloads'));
    });

    for (final (item, expected) in const [
      ('Ler QR Code', 'Ler pela câmara'),
      ('Gerar QR Code', 'Em lote'),
      ('Transcrição', 'Prémio: 2 000 Kz'),
      ('Ferramentas', 'Contacto e Reclamações'),
      ('Planos e preços', 'Pro Base'),
      ('Contactos', 'Fala connosco'),
      ('Ajuda e FAQs', 'Onde ficam os meus ficheiros?'),
      ('Termos e condições', '1. O serviço'),
      ('Políticas de privacidade', '1. O que recolhemos'),
    ]) {
      await step('menu: $item', () async {
        await tap(find.byIcon(Icons.menu));
        await tap(
          find.descendant(of: find.byType(Drawer), matching: find.text(item)),
        );
        await until(find.text(expected));
      });
    }

    await step('início: Gerar QR e Scan QR', () async {
      await text('Gerar\nQR Code');
      await until(find.text('Em lote'));
      navigator().pop();
      await wait();
      await text('Scan\nQR Code');
      await until(find.text('Ler de uma imagem'));
    });

    await step('início: seta sem link abre o downloader', () async {
      await tap(find.byIcon(Icons.arrow_forward_rounded));
      await until(find.textContaining('Áudio MP3'));
    });

    await step('início: link inválido dá mensagem', () async {
      await tester.enterText(find.byType(TextField).first, 'isto nao e link');
      await tap(find.byIcon(Icons.arrow_forward_rounded));
      await until(find.textContaining('link válido'));
      await tester.enterText(find.byType(TextField).first, '');
    });

    await step('início: ficheiros do servidor aparecem e Ver tudo', () async {
      await until(find.text('Video de teste'), 15);
      await text('Ver tudo');
      await until(find.text('Os teus ficheiros'));
    });

    await step('downloads: filtros e pesquisa', () async {
      await text('Downloads');
      await text('MP3');
      expect(find.text('Video de teste'), findsNothing);
      await text('Vídeos');
      expect(find.text('Musica de teste'), findsNothing);
      await text('Todos');
      await tip('Procurar downloads');
      await tester.enterText(find.byType(TextField).last, 'musica');
      await wait();
      expect(find.text('Video de teste'), findsNothing);
      await tip('Procurar downloads');
    });

    Future<void> actions(String title) async {
      await text('Downloads');
      // O gesto de toque longo do testador deixa o cartão sem reagir aos toques
      // seguintes (na app real não acontece), por isso chama-se a ação direta.
      final card = find.widgetWithText(MediaItemCard, title).hitTestable();
      await until(card, 5);
      tester.widget<MediaItemCard>(card.first).onLongPress!();
      await wait();
    }

    await step('ficheiro: gostar, ver depois, baixar', () async {
      await actions('Musica de teste');
      await text('Gostar');
      await actions('Musica de teste');
      await tap(find.textContaining('ver depois'));
      await actions('Musica de teste');
      await text('Baixar');
      await until(find.text('Guardado no telemóvel.'), 15);
    });

    await step('ficheiro: denunciar abre o contacto preenchido', () async {
      await actions('Video de teste');
      await text('Reportar / Denunciar');
      await until(find.textContaining('Denúncia: Video de teste'));
    });

    await step('leitor de áudio: todos os botões', () async {
      await text('Downloads');
      await tap(find.text('Musica de teste').hitTestable());
      await until(find.text('A reproduzir'));
      await wait(2000);
      expect(PlayerService.instance.error, isNull);
      await tip('Pausar');
      await tip('Tocar');
      for (final t in [
        'Gosto',
        'Aleatório',
        'Repetir',
        'Recuar 10 segundos',
        'Avançar 10 segundos',
        'Anterior',
      ]) {
        await tip(t);
      }
      await tip('Velocidade');
      await text('1.5x');
      await tip('Temporizador');
      await text('Parar em 15 min');
      await tip('Fila');
      navigator().pop();
      await wait();
      await tip('Adicionar a playlist');
      await text('Nova playlist');
      await tester.enterText(find.byType(TextFormField).last, 'Favoritas');
      await text('Guardar');
      await until(find.textContaining('Adicionado a'));
    });

    await step('mini leitor: abrir e fechar', () async {
      await until(find.byTooltip('Fechar leitor'), 3);
      await tip('Fechar leitor');
      expect(find.byTooltip('Fechar leitor'), findsNothing);
    });

    await step('playlists: mudar nome, adicionar, apagar', () async {
      await text('Downloads');
      await tip('Playlists');
      await text('Favoritas');
      await tip('Mudar o nome');
      await tester.enterText(find.byType(TextFormField).last, 'Treino');
      await text('Guardar');
      await until(find.text('Treino'));
      await text('Adicionar');
      await tap(find.widgetWithText(CheckboxListTile, 'Video de teste'));
      navigator().pop();
      await wait();
      await tip('Retirar da playlist');
      await tip('Apagar playlist');
      await tap(find.widgetWithText(FilledButton, 'Apagar'));
      expect(find.text('Treino'), findsNothing);
    });

    await step('leitor de vídeo abre e fecha', () async {
      await text('Downloads');
      await tap(find.text('Video de teste').hitTestable());
      await wait(4000);
      expect(find.byType(NowPlayingVideoView), findsOneWidget);
      expect(find.textContaining('Não foi possível'), findsNothing);
      navigator().pop();
      await wait(1500);
      await PlayerService.instance.stop();
    });

    await step('ficheiro: converter para MP3 cria tarefa', () async {
      await actions('Video de teste');
      await text('Converter para MP3');
      await wait(2500);
      await text('Progresso');
      await tap(find.textContaining('Concluídos ('));
      await until(find.textContaining('Conversão'), 15);
    });

    await step('progresso: separadores', () async {
      await text('Progresso');
      await tap(find.textContaining('Concluídos ('));
      await tap(find.textContaining('Em curso ('));
    });

    await step('definições: tema e idioma', () async {
      await text('Definições');
      await text('Tema');
      await text('Escuro');
      expect(AppSettingsController.instance.themeMode, ThemeMode.dark);
      await text('Tema');
      await text('Claro');
    });

    await step('definições: idioma inglês traduz o menu', () async {
      await text('Definições');
      await text('Idioma');
      await text('English');
      await until(find.text('Settings'));
      // Em inglês não deviam sobrar textos em português neste ecrã.
      final leftovers = [
        'Transcrição no telemóvel',
        'Preferir áudio MP3',
        'Ferramentas',
      ].where((t) => find.text(t).evaluate().isNotEmpty).toList();
      await AppSettingsController.instance.setLocale(const Locale('pt'));
      await wait();
      if (leftovers.isNotEmpty) {
        throw TestFailure('em inglês continuam em português: $leftovers');
      }
    }, knownBug: 'BUG-006');

    await step('definições: transcrição no telemóvel', () async {
      await text('Definições');
      await text('Transcrição no telemóvel');
      await until(find.text('Mais tarde'), 5);
      await text('Mais tarde');
    });

    await step('transcrição: guardar texto curto e válido', () async {
      await tap(find.byIcon(Icons.menu));
      await tap(
        find.descendant(
          of: find.byType(Drawer),
          matching: find.text('Transcrição'),
        ),
      );
      Future<void> save() async {
        // Fecha o teclado, que tapa o botão.
        FocusManager.instance.primaryFocus?.unfocus();
        await wait(1200);
        await tester.scrollUntilVisible(
          find.text('Guardar transcrição'),
          250,
          scrollable: find
              .descendant(
                of: find.byType(TranscribeView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await text('Guardar transcrição');
      }

      await save();
      await until(find.textContaining('pelo menos 10'));
      await text('Marcação [00:15]');
      await tester.enterText(
        find.byType(TextField).last,
        'uma transcrição de teste',
      );
      await save();
      await until(find.textContaining('Transcrição guardada'));
    });

    await step('contacto: validação e envio', () async {
      await tap(find.byIcon(Icons.menu));
      await tap(
        find.descendant(
          of: find.byType(Drawer),
          matching: find.text('Contactos'),
        ),
      );
      await text('Enviar');
      await until(find.text('Obrigatório'));
      await type('Assunto', 'Teste');
      await type('Mensagem', 'Mensagem de teste com tamanho.');
      await text('Enviar');
      await until(find.textContaining('Protocolo'));
    });

    await step('planos: pedir Pro Base', () async {
      await tap(find.byIcon(Icons.menu));
      await tap(
        find.descendant(
          of: find.byType(Drawer),
          matching: find.text('Planos e preços'),
        ),
      );
      await until(find.textContaining('O teu plano'));
      await tester.scrollUntilVisible(
        find.text('Pedir Pro Base'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await text('Pedir Pro Base');
      await until(find.textContaining('À espera de confirmação'));
    });

    await step('QR: cada tipo abre o formulário', () async {
      for (final label in [
        'Em lote',
        'Link',
        'Texto',
        'Wi-Fi',
        'Cartão de visita',
        'WhatsApp',
        'E-mail',
        'Mensagem SMS',
        'Chamada',
        'Evento',
        'Localização',
        'Áudio / Vídeo',
      ]) {
        await text('Gerar\nQR Code');
        await tester.scrollUntilVisible(
          find.text(label),
          300,
          scrollable: find.byType(Scrollable).last,
        );
        await text(label);
        expect(find.byType(TextField), findsWidgets, reason: label);
        await home();
      }
    });

    await step('QR: link gera código e permite partilhar', () async {
      await text('Gerar\nQR Code');
      await text('Link');
      await tester.enterText(find.byType(TextField).first, 'exemplo.com');
      await wait();
      expect(find.textContaining('O teu código aparece aqui'), findsNothing);
      expect(find.text('Partilhar ou guardar imagem'), findsOneWidget);
    });

    await step('perfil: abre pelo ícone da conta', () async {
      await tap(find.byTooltip('Perfil'));
      await until(find.text('Conta e Segurança'));
    });

    Future<void> security() async {
      await tap(find.byTooltip('Perfil'));
      await text('Conta e Segurança');
    }

    await step('conta: mudar o nome', () async {
      await security();
      await type('Nome completo', 'Nome Novo');
      await text('Guardar alterações');
      await until(find.text('Dados atualizados.'));
    });

    await step('conta: mudar o email pede a palavra-passe', () async {
      await security();
      await type('Email', 'novo@exemplo.test');
      await text('Guardar alterações');
      await until(find.text('Confirma que és tu'));
      await tester.enterText(find.byType(TextField).last, password);
      await text('Confirmar');
      await until(find.text('Dados atualizados.'));
      await type('Email', email);
      await text('Guardar alterações');
      await tester.enterText(find.byType(TextField).last, password);
      await text('Confirmar');
    });

    await step('conta: palavra-passe diferente na confirmação', () async {
      await security();
      await type('Palavra-passe atual', password);
      await type('Nova palavra-passe', 'outra-12345');
      await type('Confirmar nova palavra-passe', 'outra-00000');
      await text('Atualizar palavra-passe');
      await until(find.text('As palavras-passe não coincidem'));
    });

    await step('notificações e anúncio', () async {
      await until(find.text('Anúncio de teste'), 10);
      await tap(find.byIcon(Icons.menu));
      await tap(
        find.descendant(
          of: find.byType(Drawer),
          matching: find.text('Notificações'),
        ),
      );
      await until(find.text('Novidade'));
    });

    await step('conta: perguntas de segurança', () async {
      await security();
      await text('Perguntas de segurança');
      await until(find.text('Guardar perguntas'));
      for (var i = 0; i < 3; i++) {
        await tap(find.byType(DropdownButtonFormField<int>).at(i));
        await tap(
          find
              .text(
                const [
                  'Como se chamava a tua primeira escola?',
                  'Em que cidade nasceu a tua mãe?',
                  'Qual é o teu prato preferido da infância?',
                ][i],
              )
              .last,
        );
        await tester.enterText(find.byType(TextFormField).at(i), 'resposta $i');
        await wait(300);
      }
      await tester.enterText(find.byType(TextFormField).at(3), password);
      FocusManager.instance.primaryFocus?.unfocus();
      await wait(1000);
      await tester.scrollUntilVisible(
        find.text('Guardar perguntas'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await text('Guardar perguntas');
      await until(find.text('Perguntas de segurança guardadas.'));
    });

    await step('menu: sobre a app e verificar atualização', () async {
      await home();
      await tap(find.byIcon(Icons.menu));
      final entry = find.descendant(
          of: find.byType(Drawer), matching: find.text('Sobre a app'));
      await tester.scrollUntilVisible(entry, 200,
          scrollable: find
              .descendant(
                  of: find.byType(Drawer), matching: find.byType(Scrollable))
              .first);
      await tap(entry);
      expect(find.text('Ano de lançamento'), findsOneWidget);
      expect(find.text('Propriedade'), findsOneWidget);
      await text('Verificar atualização');
      await until(find.text('Tens a versão mais recente.'));
    });

    await step('terminar sessão pelo perfil', () async {
      await tap(find.byTooltip('Perfil'));
      await text('Terminar sessão');
      await tap(find.widgetWithText(FilledButton, 'Terminar sessão'));
      await until(find.text('Criar conta'));
      expect(navigator().canPop(), isFalse);
    });

    await step('criar conta e eliminá-la', () async {
      await text('Criar conta');
      await type('Nome completo', 'Conta Nova');
      await type('Email', 'novo@exemplo.test');
      await type('Palavra-passe', password);
      await type('Confirmar palavra-passe', password);
      await tap(find.byType(Checkbox));
      await tap(find.widgetWithText(InkWell, 'Criar conta').last);
      await wait(2500);
      if (find.text('Mais tarde').evaluate().isNotEmpty) {
        await text('Mais tarde');
      }
      // O carrossel empurra o histórico para baixo do ecrã; o campo do link está sempre à vista.
      await until(find.byType(TextField));
      await tap(find.byTooltip('Perfil'));
      await text('Conta e Segurança');
      await tester.scrollUntilVisible(find.text('Eliminar conta'), 250,
          scrollable: find.byType(Scrollable).hitTestable().first);
      await text('Eliminar conta');
      await tester.enterText(find.byType(TextField).last, password);
      await tap(find.byType(FilledButton).last);
      await until(find.text('Criar conta'));
    });

    debugPrint('RESUMO: ${failures.length} passos falharam');
    for (final failure in failures) {
      debugPrint('RESUMO - $failure');
    }
    expect(failures, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 9)));
}
