import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_version.dart';
import '../services/update_service.dart';

Future<void> showUpdateDialog(BuildContext context, Release release) =>
    showDialog<void>(
      context: context,
      builder: (_) => UpdateDialog(release: release),
    );

/// Avisa que há uma versão nova, com as novidades e a instalação verificada.
class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, required this.release});

  final Release release;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  double? _progress;
  String? _error;

  Future<void> _install() async {
    setState(() {
      _progress = 0;
      _error = null;
    });
    final error = await UpdateService.downloadAndInstall(
      widget.release,
      (value) {
        if (mounted) setState(() => _progress = value);
      },
    );
    if (!mounted) return;
    setState(() {
      _progress = null;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final release = widget.release;
    final megabytes = release.size / 1048576;
    return AlertDialog(
      title: Text('Versão ${release.version} disponível'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tens a ${AppVersion.name}.'
            '${megabytes > 0 ? ' A atualização ocupa ${megabytes.toStringAsFixed(0)} MB.' : ''}',
          ),
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse(release.notesUrl),
              mode: LaunchMode.externalApplication,
            ),
            child: const Text('Ver o que mudou'),
          ),
          if (_progress != null) LinearProgressIndicator(value: _progress),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Mais tarde'),
        ),
        if (UpdateService.canInstall)
          FilledButton(
            onPressed: _progress == null ? _install : null,
            child: const Text('Atualizar'),
          ),
      ],
    );
  }
}
