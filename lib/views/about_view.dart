import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_version.dart';
import '../controllers/app_settings_controller.dart';
import '../services/update_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/flw_logo.dart';
import '../widgets/update_dialog.dart';

/// Sobre a app: propriedade, ano, versão e verificação de atualizações.
class AboutView extends StatefulWidget {
  const AboutView({super.key});

  @override
  State<AboutView> createState() => _AboutViewState();
}

class _AboutViewState extends State<AboutView> {
  bool _checking = false;
  String _owner = AppVersion.owner;
  String? _message;

  @override
  void initState() {
    super.initState();
    UpdateService.check().then((result) {
      if (mounted) setState(() => _owner = result.owner);
    });
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _message = null;
    });
    final result = await UpdateService.check();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _owner = result.owner;
      _message = switch (result.state) {
        UpdateState.current => 'Tens a versão mais recente.',
        UpdateState.unreachable =>
          'Não foi possível verificar. Verifica a ligação à Internet.',
        UpdateState.available => null,
      };
    });
    if (result.state == UpdateState.available) {
      await showUpdateDialog(context, result.release!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sobre a app')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        children: [
          const Center(child: FlwMark(size: 80)),
          const SizedBox(height: AppSpacing.md),
          const Center(child: FlwWordmark(fontSize: 22)),
          const SizedBox(height: AppSpacing.xl),
          ListTile(
            title: const Text('Versão'),
            trailing: Text('${AppVersion.name} (${AppVersion.build})'),
          ),
          const ListTile(
            title: Text('Ano de lançamento'),
            trailing: Text('${AppVersion.releaseYear}'),
          ),
          ListTile(title: const Text('Propriedade'), subtitle: Text(_owner)),
          const SizedBox(height: AppSpacing.lg),
          FilledButton.icon(
            onPressed: _checking ? null : _check,
            icon: _checking
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.system_update_rounded),
            label: const Text('Verificar atualização'),
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: Text(_message!, textAlign: TextAlign.center),
            ),
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse(
                  '${AppSettingsController.instance.apiBaseUrl}/versoes'),
              mode: LaunchMode.externalApplication,
            ),
            child: const Text('Novidades e vantagens da app'),
          ),
        ],
      ),
    );
  }
}
