import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flw_downloader/controllers/app_settings_controller.dart';
import 'package:flw_downloader/main.dart';
import 'package:flw_downloader/services/platform_bridge.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('terminar sessão deita fora todos os ecrãs anteriores',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    // Sem telemóvel não há pasta da app: responde logo em vez de ficar à espera.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => '.');
    final controller = AppSettingsController.instance;
    await controller.signIn(
        userId: '1', email: 'ana@exemplo.test', apiKey: 'chave-de-teste');
    returnToRootOnSessionChange();

    final navigator = PlatformBridge.instance.navigatorKey;
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigator,
      home: const Text('primeiro'),
    ));
    navigator.currentState!.push(
        MaterialPageRoute(builder: (_) => const Text('ecrã aberto')));
    await tester.pumpAndSettle();

    await controller.signOut();
    await tester.pumpAndSettle();

    expect(find.text('ecrã aberto'), findsNothing);
    expect(find.text('primeiro', skipOffstage: false), findsNothing);
    expect(navigator.currentState!.canPop(), isFalse);
  });
}
