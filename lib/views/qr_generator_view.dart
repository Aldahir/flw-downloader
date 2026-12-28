import 'dart:typed_data';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/gradient_button.dart';

/// QR Code Generator view wired to POST /api/v1/qr/create on the local API (port 1066).
class QrGeneratorView extends StatefulWidget {
  const QrGeneratorView({super.key});

  @override
  State<QrGeneratorView> createState() => _QrGeneratorViewState();
}

class _QrGeneratorViewState extends State<QrGeneratorView> {
  static const List<(String, String, IconData)> _types = [
    ('Link', 'url', Icons.link_rounded),
    ('Texto', 'text', Icons.notes_rounded),
    ('Wi-Fi', 'wifi', Icons.wifi_rounded),
    ('WhatsApp', 'whatsapp', Icons.chat_outlined),
    ('Contacto', 'vcard', Icons.person_outline_rounded),
    ('E-mail', 'email', Icons.email_outlined),
    ('Chamada', 'tel', Icons.call_outlined),
    ('Evento', 'event', Icons.event_outlined),
  ];

  int _selectedType = 0;
  final TextEditingController _contentController = TextEditingController();
  bool _generating = false;
  Uint8List? _qrBytes;
  String? _statusMsg;

  @override
  void dispose() {
    _contentController.dispose();
    super.dispose();
  }

  static const Map<String, String> _hints = {
    'url': 'https://exemplo.com',
    'text': 'Escreve o texto',
    'wifi': 'NomeDaRede;palavra-passe',
    'whatsapp': '244 923 000 000',
    'vcard': 'Nome;telefone;email',
    'email': 'alguem@exemplo.com',
    'tel': '+244 923 000 000',
    'event': 'Título;AAAAMMDD;local',
  };

  /// Converte o texto escrito no formato que os leitores de QR reconhecem.
  String _payload(String type, String text) {
    final parts = text.split(';').map((p) => p.trim()).toList();
    String part(int i) => parts.length > i ? parts[i] : '';
    String esc(String v) =>
        v.replaceAllMapped(RegExp(r'[\\;,:"]'), (m) => '\\${m[0]}');
    return switch (type) {
      'wifi' =>
        'WIFI:T:${part(1).isEmpty ? 'nopass' : 'WPA'};S:${esc(part(0))};P:${esc(part(1))};;',
      'whatsapp' => 'https://wa.me/${text.replaceAll(RegExp(r'\D'), '')}',
      'vcard' =>
        'BEGIN:VCARD\nVERSION:3.0\nFN:${part(0)}\nTEL:${part(1)}\nEMAIL:${part(2)}\nEND:VCARD',
      'email' => 'mailto:$text',
      'tel' => 'tel:${text.replaceAll(' ', '')}',
      'event' =>
        'BEGIN:VEVENT\nSUMMARY:${part(0)}\nDTSTART:${part(1)}\nLOCATION:${part(2)}\nEND:VEVENT',
      _ => text,
    };
  }

  Future<void> _share() async {
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(_qrBytes!, mimeType: 'image/png')],
        fileNameOverrides: ['qrcode.png'],
        sharePositionOrigin:
            box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Future<void> _generate() async {
    final text = _contentController.text.trim();
    if (text.isEmpty) {
      setState(() => _statusMsg = 'Introduz os dados para gerar o QR Code.');
      return;
    }

    setState(() {
      _generating = true;
      _statusMsg = null;
      _qrBytes = null;
    });

    final bytes = await ApiService.instance.createQrPng(
      data: _payload(_types[_selectedType].$2, text),
    );

    if (!mounted) return;
    setState(() {
      _generating = false;
      _qrBytes = bytes;
      _statusMsg = bytes != null
          ? 'QR Code gerado.'
          : 'Não foi possível gerar. Verifica a ligação à API.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final current = _types[_selectedType];

    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            const VidSnapAppBar(
              title: 'Gerar QR Code',
              trailing: SizedBox(width: 38),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xs,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                children: [
                  Text(
                    'Tipo de código QR',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textOf(context),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(_types.length, (i) {
                      final selected = i == _selectedType;
                      return ChoiceChip(
                        avatar: Icon(
                          _types[i].$3,
                          size: 16,
                          color: selected
                              ? Colors.white
                              : AppColors.accentTextOf(context),
                        ),
                        label: Text(_types[i].$1),
                        selected: selected,
                        selectedColor: AppColors.accent,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: selected
                              ? Colors.white
                              : AppColors.textOf(context),
                        ),
                        onSelected: (_) => setState(() {
                          _selectedType = i;
                          _qrBytes = null;
                          _statusMsg = null;
                        }),
                      );
                    }),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  TextField(
                    controller: _contentController,
                    maxLines: current.$1 == 'Texto' ? 4 : 2,
                    decoration: InputDecoration(
                      labelText: 'Conteúdo (${current.$1})',
                      hintText: _hints[current.$2],
                      filled: true,
                      fillColor: AppColors.surfaceOf(context),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  GradientButton(
                    label: _generating ? 'A gerar...' : 'Gerar QR Code',
                    icon: Icons.qr_code_2_rounded,
                    onPressed: _generating ? null : _generate,
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  // Preview container
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceOf(context),
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      border: Border.all(color: AppColors.borderOf(context)),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 196,
                          height: 196,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(AppRadius.lg),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: _generating
                              ? const Center(child: CircularProgressIndicator())
                              : _qrBytes != null
                                  ? Image.memory(
                                      _qrBytes!,
                                      fit: BoxFit.contain,
                                    )
                                  : const Icon(
                                      Icons.qr_code_2_rounded,
                                      size: 132,
                                      color: AppColors.textSubtle,
                                    ),
                        ),
                        if (_qrBytes != null) ...[
                          const SizedBox(height: AppSpacing.md),
                          OutlinedButton.icon(
                            onPressed: _share,
                            icon: const Icon(Icons.share_outlined),
                            label: const Text('Partilhar ou guardar'),
                          ),
                        ],
                        if (_statusMsg != null) ...[
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            _statusMsg!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _qrBytes != null
                                  ? AppColors.success
                                  : AppColors.mutedOf(context),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
