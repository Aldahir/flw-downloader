import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../qr/qr_types.dart';
import '../theme/app_tokens.dart';
import '../views/video_downloader_view.dart';
import 'gradient_button.dart';
import 'qr_design_panel.dart' show shareOrigin;

/// Mostra um código lido e o que se pode fazer com ele.
class QrResultCard extends StatelessWidget {
  const QrResultCard({super.key, required this.raw});

  final String raw;

  void _notify(BuildContext context, String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _copy(BuildContext context, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (context.mounted) _notify(context, 'Copiado.');
  }

  Future<void> _open(BuildContext context, Uri link) async {
    var opened = false;
    try {
      opened = await launchUrl(link, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened && context.mounted) {
      _notify(context, 'Nenhuma aplicação consegue abrir isto.');
    }
  }

  /// Entrega um contacto ou evento à aplicação do telemóvel.
  Future<void> _openAsFile(BuildContext context, String name) async {
    final dir = await getTemporaryDirectory();
    final file = await File('${dir.path}/$name').writeAsString(raw);
    final result = await OpenFilex.open(file.path);
    if (result.type != ResultType.done && context.mounted) {
      _notify(context, 'Não foi possível abrir. Usa "Partilhar".');
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = interpretQr(raw);
    final link = content.link;
    final copy = content.copy;
    final action = switch (content.kind) {
      'url' => 'Abrir link',
      'email' => 'Escrever email',
      'tel' => 'Ligar',
      'sms' => 'Escrever SMS',
      'geo' => 'Ver no mapa',
      _ => null,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: AppColors.surfaceTintOf(context),
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(content.title,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700)),
              for (final (label, value) in content.rows) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(label,
                    style: TextStyle(
                        fontSize: 11.5, color: AppColors.mutedOf(context))),
                SelectableText(value,
                    style: TextStyle(color: AppColors.textOf(context))),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (link != null && action != null)
          GradientButton(
            label: action,
            icon: Icons.open_in_new_rounded,
            onPressed: () => _open(context, link),
          ),
        if (content.kind == 'vcard')
          GradientButton(
            label: 'Guardar contacto',
            icon: Icons.person_add_alt_1_outlined,
            onPressed: () => _openAsFile(context, 'contacto.vcf'),
          ),
        if (content.kind == 'event')
          GradientButton(
            label: 'Juntar ao calendário',
            icon: Icons.event_available_outlined,
            onPressed: () => _openAsFile(context, 'evento.ics'),
          ),
        if (copy != null && copy.isNotEmpty)
          GradientButton(
            label: 'Copiar palavra-passe',
            icon: Icons.key_rounded,
            onPressed: () => _copy(context, copy),
          ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _copy(context, raw),
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Copiar'),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => SharePlus.instance.share(ShareParams(
                    text: raw, sharePositionOrigin: shareOrigin(context))),
                icon: const Icon(Icons.share_outlined),
                label: const Text('Partilhar'),
              ),
            ),
          ],
        ),
        if (content.kind == 'url')
          TextButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => VideoDownloaderView(initialUrl: raw))),
            icon: const Icon(Icons.download_rounded),
            label: const Text('Descarregar deste link'),
          ),
      ],
    );
  }
}
