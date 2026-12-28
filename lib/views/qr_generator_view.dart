import 'package:flutter/material.dart';

import '../qr/qr_types.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import 'qr_batch_view.dart';
import 'qr_form_view.dart';

/// Escolha do tipo de código QR; cada um abre o seu próprio ecrã.
class QrGeneratorView extends StatelessWidget {
  const QrGeneratorView({super.key});

  Widget _tile(BuildContext context, IconData icon, String title, String hint,
      Widget Function() page) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Material(
        color: AppColors.surfaceOf(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: AppColors.borderOf(context)),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Icon(icon, color: AppColors.accentTextOf(context)),
          title: Text(title,
              style:
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          subtitle: Text(hint, style: const TextStyle(fontSize: 12)),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => page())),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            const VidSnapAppBar(
                title: 'Gerar QR Code', trailing: SizedBox(width: 38)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg,
                    AppSpacing.xs, AppSpacing.lg, AppSpacing.xxl),
                children: [
                  _tile(context, Icons.grid_view_rounded, 'Em lote',
                      'Vários códigos numerados num ZIP', () => const QrBatchView()),
                  const SizedBox(height: AppSpacing.sm),
                  for (final type in qrTypes)
                    _tile(context, type.icon, type.label, type.hint,
                        () => QrFormView(type: type)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
