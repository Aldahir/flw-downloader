import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flw_downloader/controllers/app_settings_controller.dart';
import 'package:flw_downloader/models/media_models.dart';
import 'package:flw_downloader/views/video_downloader_view.dart';
import 'package:flw_downloader/widgets/download_progress_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('um só cartão durante o download e campos limpos no fim',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => '.');
    // O ambiente de testes bloqueia a rede; aqui a API é um servidor local falso.
    HttpOverrides.global = null;
    final server = (await tester.runAsync(
        () => HttpServer.bind(InternetAddress.loopbackIPv4, 0)))!;
    server.listen((request) {
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'job_id': 'abc'}))
        ..close();
    });
    final controller = AppSettingsController.instance;
    await controller.signIn(
        userId: '1', email: 'ana@exemplo.test', apiKey: 'chave-de-teste');
    await controller.setApiBaseUrl('http://127.0.0.1:${server.port}');

    const link = 'https://exemplo.test/video';
    await tester.pumpWidget(const MaterialApp(
      home: VideoDownloaderView(
        initialUrl: link,
        initialInfo: {'title': 'Feliz Natal', 'platform': 'LinkedIn'},
      ),
    ));
    await tester.pump();
    expect(find.text('Descarregar'), findsOneWidget);
    expect(find.text('Feliz Natal'), findsOneWidget);

    await tester.tap(find.text('Descarregar vídeo'));
    // Alterna o relógio dos testes com o real, para o pedido HTTP andar.
    for (var i = 0; i < 100 && controller.activeTasks.isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump();
    expect(find.byType(DownloadProgressCard), findsOneWidget);
    expect(find.text('Feliz Natal'), findsOneWidget); // sem cartão repetido
    expect(find.text('A descarregar…'), findsOneWidget);

    await controller.completeActiveTask(
      'abc',
      MediaItem(
        id: 'abc',
        title: 'Feliz Natal',
        platform: PlatformType.facebook,
        type: MediaType.video,
        qualityLabel: 'Auto',
        sizeMb: 1,
        duration: const Duration(seconds: 10),
        subtitleTag: 'MP4',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(DownloadProgressCard), findsNothing);
    expect(find.text('Feliz Natal'), findsNothing);
    expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text, '');
    expect(FocusManager.instance.primaryFocus?.context?.widget,
        isNot(isA<EditableText>()));
    expect(find.text('Download concluído.'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    // Deixa acabar os prazos do pedido HTTP.
    await tester.pump(const Duration(minutes: 2));
    await tester.runAsync(() => server.close(force: true));
  });
}
