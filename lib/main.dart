import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'controllers/app_settings_controller.dart';
import 'l10n/app_strings.dart';
import 'services/download_manager.dart';
import 'theme/app_tokens.dart';
import 'views/splash_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettingsController.instance.load();
  _returnToRootOnSessionChange();
  DownloadManager.instance.init();
  runApp(const FlowDownloaderApp());
}

final _navigatorKey = GlobalKey<NavigatorState>();

/// Ao entrar ou sair da conta, fecha os ecrãs abertos por cima do principal.
void _returnToRootOnSessionChange() {
  final controller = AppSettingsController.instance;
  var authenticated = controller.isAuthenticated;
  controller.addListener(() {
    if (controller.isAuthenticated == authenticated) return;
    authenticated = controller.isAuthenticated;
    _navigatorKey.currentState?.popUntil((route) => route.isFirst);
  });
}

class FlowDownloaderApp extends StatelessWidget {
  const FlowDownloaderApp({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppSettingsController.instance;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          navigatorKey: _navigatorKey,
          title: 'FLW Downloader',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: controller.themeMode,
          locale: controller.locale,
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          localeResolutionCallback: (deviceLocale, supportedLocales) {
            if (deviceLocale != null) {
              for (final loc in supportedLocales) {
                if (loc.languageCode == deviceLocale.languageCode) {
                  return loc;
                }
              }
            }
            return const Locale('pt');
          },
          home: const SplashView(),
        );
      },
    );
  }
}
