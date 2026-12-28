import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/api_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/gradient_button.dart';

/// Planos, pedidos de pagamento e envio do comprovativo.
class PlansView extends StatefulWidget {
  const PlansView({super.key});

  @override
  State<PlansView> createState() => _PlansViewState();
}

class _PlansViewState extends State<PlansView> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await ApiService.instance.billing();
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
  }

  Future<void> _run(Future<ActionResult> Function() action) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final res = await action();
    messenger.showSnackBar(SnackBar(content: Text(res.message)));
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _sendProof(String id) async {
    final file = await ImagePicker()
        .pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    if (file == null) return;
    await _run(() => ApiService.instance.uploadProof(id, file.path));
  }

  static String _kz(int value) => value == 0
      ? '0 Kz'
      : '${value ~/ 1000} ${(value % 1000).toString().padLeft(3, '0')} Kz / 30 dias';

  Widget _card({required Widget child, bool highlight = false}) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: highlight
                ? AppColors.surfaceTintOf(context)
                : AppColors.surfaceOf(context),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(
              color:
                  highlight ? AppColors.accent : AppColors.borderOf(context),
            ),
          ),
          child: child,
        ),
      );

  Widget _title(String text) => Text(text,
      style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: AppColors.textOf(context)));

  List<Widget> _content(Map<String, dynamic> data) {
    final current = data['current'] as Map;
    final payment = data['payment'] as Map;
    final requests = (data['requests'] as List).cast<Map>();
    final pending = requests.any((r) => r['status'] == 'pending');
    const names = {
      'entity': 'Entidade Multicaixa',
      'reference': 'Referência Multicaixa',
      'iban': 'IBAN',
      'bank': 'Banco',
      'multicaixa': 'Multicaixa Express',
    };
    const states = {
      'pending': 'À espera de confirmação',
      'approved': 'Aprovado',
      'rejected': 'Recusado',
    };
    return [
      _card(
        highlight: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'O teu plano: ${current['label']}'
              '${current['until'] != null ? ' até ${current['until']}' : ''}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            // Servidores antigos ainda não enviam o consumo.
            if (data['usage'] case final Map usage) ...[
              const SizedBox(height: 6),
              if (usage['limited'] == true)
                Text('Hoje restam-te ${usage['downloads_left']} de '
                    '${usage['per_day']} downloads '
                    '(${usage['hq_left']} acima de ${usage['max_height']}p).')
              else
                const Text('Downloads sem limite diário.'),
              Text('Espaço no servidor: ${usage['storage_used_mb']} MB de '
                  '${(usage['storage_mb'] as int) ~/ 1024} GB.'),
            ],
          ],
        ),
      ),
      for (final r in requests.where((r) => r['status'] != 'approved'))
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Pedido ${r['label']} · ${states[r['status']]}'),
              const SizedBox(height: 6),
              SelectableText(
                  'Indica a referência ${r['reference']} · ${r['amount_kz']} Kz'),
              if ((r['note'] ?? '') != '') Text('Motivo: ${r['note']}'),
              if (r['status'] == 'pending') ...[
                const SizedBox(height: 8),
                if (payment.isEmpty)
                  const Text(
                      'Os dados de pagamento ainda não estão configurados no servidor. Usa Contactos.')
                else
                  for (final e in payment.entries)
                    SelectableText('${names[e.key]}: ${e.value}'),
                const SizedBox(height: AppSpacing.md),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _sendProof(r['id'] as String),
                  icon: const Icon(Icons.upload_file_rounded, size: 18),
                  label: Text(r['has_proof'] == true
                      ? 'Trocar comprovativo'
                      : 'Enviar comprovativo'),
                ),
              ],
            ],
          ),
        ),
      for (final plan in (data['plans'] as List).cast<Map>())
        _card(
          highlight: plan['popular'] == true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('${plan['label']}'),
              const SizedBox(height: 4),
              Text(_kz(plan['price'] as int),
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.accentTextOf(context))),
              const SizedBox(height: 8),
              for (final benefit in plan['benefits'] as List) Text('• $benefit'),
              if (plan['price'] != 0 && plan['id'] != current['plan']) ...[
                const SizedBox(height: AppSpacing.md),
                GradientButton(
                  label: 'Pedir ${plan['label']}',
                  height: 42,
                  onPressed: _busy || pending
                      ? null
                      : () => _run(() => ApiService.instance
                          .requestPlan(plan['id'] as String)),
                ),
              ],
            ],
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            const VidSnapAppBar(
              title: 'Planos e preços',
              trailing: SizedBox(width: 38),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        children: data == null
                            ? [
                                const Text(
                                    'Não foi possível carregar os planos. Puxa para tentar de novo.')
                              ]
                            : _content(data),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
