import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../qr/qr_render.dart';
import '../qr/qr_types.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/gradient_button.dart';
import '../widgets/qr_design_panel.dart';

/// Vários códigos em sequência (bilhetes, senhas, etiquetas), num ZIP.
class QrBatchView extends StatefulWidget {
  const QrBatchView({super.key});

  @override
  State<QrBatchView> createState() => _QrBatchViewState();
}

class _QrBatchViewState extends State<QrBatchView> {
  final _template = TextEditingController();
  final _start = TextEditingController(text: '1');
  final _end = TextEditingController(text: '20');
  final _design = QrDesign();
  double? _progress;

  @override
  void dispose() {
    _template.dispose();
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  void _notify(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _generate() async {
    final origin = shareOrigin(context);
    try {
      final items = buildBatch(_template.text, _start.text, _end.text);
      setState(() => _progress = 0);
      final archive = Archive();
      for (var i = 0; i < items.length; i++) {
        final (name, text) = items[i];
        final png = await qrPng(
            qrMatrix(text, strong: _design.logo != null), _design,
            size: 600);
        archive.addFile(ArchiveFile.bytes('$name.png', png));
        if (!mounted) return;
        setState(() => _progress = (i + 1) / items.length);
      }
      archive.addFile(
          ArchiveFile.bytes('lote.csv', utf8.encode(batchCsv(items))));
      await SharePlus.instance.share(ShareParams(
        files: [
          XFile.fromData(ZipEncoder().encodeBytes(archive),
              mimeType: 'application/zip'),
        ],
        fileNameOverrides: ['qr-lote.zip'],
        sharePositionOrigin: origin,
      ));
    } on QrFieldError catch (e) {
      _notify(e.message);
    } catch (_) {
      if (mounted) _notify('Não foi possível gerar o lote. Encurta o modelo.');
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _progress != null;
    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            const VidSnapAppBar(
                title: 'QR em lote', trailing: SizedBox(width: 38)),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg,
                    AppSpacing.xs, AppSpacing.lg, AppSpacing.xxl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Escreve um modelo com {n}: cada código recebe o seu número. '
                      'Recebes um ZIP com as imagens e um índice (lote.csv). '
                      'Máximo $qrBatchMax.',
                      style: TextStyle(color: AppColors.mutedOf(context)),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: _template,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Modelo',
                        hintText: 'https://exemplo.com/bilhete/{n}',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        for (final (controller, label) in [
                          (_start, 'De'),
                          (_end, 'Até'),
                        ]) ...[
                          Expanded(
                            child: TextField(
                              controller: controller,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(labelText: label),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    QrDesignPanel(
                        design: _design, onChanged: () => setState(() {})),
                    const SizedBox(height: AppSpacing.lg),
                    if (busy) ...[
                      LinearProgressIndicator(value: _progress),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    GradientButton(
                      label: busy ? 'A gerar…' : 'Gerar e partilhar ZIP',
                      icon: Icons.folder_zip_outlined,
                      onPressed: busy ? null : _generate,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
