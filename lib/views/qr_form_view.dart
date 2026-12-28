import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../qr/qr_render.dart';
import '../qr/qr_types.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_header.dart';
import '../widgets/gradient_button.dart';
import '../widgets/qr_design_panel.dart';

/// Formulário de um tipo de código QR, com pré-visualização imediata.
class QrFormView extends StatefulWidget {
  const QrFormView({super.key, required this.type});

  final QrType type;

  @override
  State<QrFormView> createState() => _QrFormViewState();
}

class _QrFormViewState extends State<QrFormView> {
  final Map<String, Object?> _values = {};
  final QrDesign _design = QrDesign();

  Future<void> _share(List<List<bool>> matrix) async {
    final origin = shareOrigin(context);
    final bytes = await qrPng(matrix, _design);
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(bytes, mimeType: 'image/png')],
      fileNameOverrides: ['qr-${widget.type.id}.png'],
      sharePositionOrigin: origin,
    ));
  }

  Future<void> _shareText(String text) async {
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(utf8.encode(text), mimeType: 'text/plain')],
      fileNameOverrides: ['qr-${widget.type.id}.txt'],
      sharePositionOrigin: shareOrigin(context),
    ));
  }

  Future<void> _pickDate(String key) async {
    final now = DateTime.now();
    final current = _values[key] as DateTime? ?? now;
    final day = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(current));
    if (time == null || !mounted) return;
    setState(() => _values[key] =
        DateTime(day.year, day.month, day.day, time.hour, time.minute));
  }

  Widget _field(QrField field) {
    final label = field.required ? '${field.label} *' : field.label;
    switch (field.kind) {
      case QrFieldKind.check:
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          value: _values[field.key] == true,
          onChanged: (v) => setState(() => _values[field.key] = v),
        );
      case QrFieldKind.choice:
        return DropdownButtonFormField<String>(
          initialValue: field.options.first.$1,
          decoration: InputDecoration(labelText: label),
          items: [
            for (final (value, text) in field.options)
              DropdownMenuItem(value: value, child: Text(text)),
          ],
          onChanged: (v) => setState(() => _values[field.key] = v),
        );
      case QrFieldKind.dateTime:
        final value = _values[field.key] as DateTime?;
        final loc = MaterialLocalizations.of(context);
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          subtitle: Text(value == null
              ? 'Toca para escolher'
              : '${loc.formatMediumDate(value)} · ${TimeOfDay.fromDateTime(value).format(context)}'),
          trailing: const Icon(Icons.calendar_today_outlined),
          onTap: () => _pickDate(field.key),
        );
      default:
        final area = field.kind == QrFieldKind.area;
        return TextFormField(
          key: ValueKey(field.key),
          maxLength: field.max,
          minLines: area ? 3 : 1,
          maxLines: area ? 6 : 1,
          autocorrect: area,
          keyboardType: switch (field.kind) {
            QrFieldKind.phone => TextInputType.phone,
            QrFieldKind.email => TextInputType.emailAddress,
            QrFieldKind.number => const TextInputType.numberWithOptions(
                decimal: true, signed: true),
            QrFieldKind.area => TextInputType.multiline,
            _ => TextInputType.text,
          },
          decoration: InputDecoration(labelText: label, hintText: field.hint),
          onChanged: (v) => setState(() => _values[field.key] = v),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    String? text;
    String? problem;
    List<List<bool>>? matrix;
    try {
      text = widget.type.build(_values);
      matrix = qrMatrix(text, strong: _design.logo != null);
    } on QrFieldError catch (e) {
      if (_values.isNotEmpty) problem = e.message;
    } catch (_) {
      problem = 'Há demasiada informação para um código QR. Escreve menos.';
    }
    final warning = readabilityWarning(_design.fg, _design.bg);

    return Scaffold(
      backgroundColor: AppColors.bgOf(context),
      body: SafeArea(
        child: Column(
          children: [
            VidSnapAppBar(
                title: widget.type.label,
                trailing: const SizedBox(width: 38)),
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg,
                    AppSpacing.xs, AppSpacing.lg, AppSpacing.xxl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(widget.type.hint,
                        style: TextStyle(color: AppColors.mutedOf(context))),
                    for (final field in widget.type.fields) ...[
                      const SizedBox(height: AppSpacing.md),
                      _field(field),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    QrDesignPanel(
                        design: _design, onChanged: () => setState(() {})),
                    const SizedBox(height: AppSpacing.md),
                    Center(
                      child: SizedBox(
                        width: 240,
                        child: matrix == null
                            ? Container(
                                height: 240,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  border: Border.all(
                                      color: AppColors.borderOf(context)),
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.lg),
                                ),
                                child: Text(problem ?? 'O teu código aparece aqui.',
                                    textAlign: TextAlign.center),
                              )
                            : AspectRatio(
                                aspectRatio:
                                    1 / qrAspect(matrix.length, _design),
                                child: Semantics(
                                  label: 'Código QR: ${widget.type.label}',
                                  child: CustomPaint(
                                      painter: QrPainter(matrix, _design)),
                                ),
                              ),
                      ),
                    ),
                    if (matrix != null && warning != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(warning,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12)),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    GradientButton(
                      label: 'Partilhar ou guardar imagem',
                      icon: Icons.share_outlined,
                      onPressed: matrix == null ? null : () => _share(matrix!),
                    ),
                    if (text != null && matrix != null)
                      TextButton(
                        onPressed: () => _shareText(text!),
                        child: const Text('Partilhar o conteúdo em texto'),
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
