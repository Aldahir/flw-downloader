import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../qr/qr_render.dart';
import '../theme/app_tokens.dart';

const _foregrounds = [
  Color(0xFF111827),
  AppColors.accent,
  Color(0xFF1D4ED8),
  Color(0xFF7C3AED),
  Color(0xFFB91C1C),
];
const _backgrounds = [
  Colors.white,
  Color(0xFFFEF9C3),
  Color(0xFFE0F2FE),
  Color(0xFF111827),
];

/// Escolha de forma, cores, moldura e logótipo.
class QrDesignPanel extends StatelessWidget {
  const QrDesignPanel(
      {super.key, required this.design, required this.onChanged});

  final QrDesign design;
  final VoidCallback onChanged;

  Future<void> _pickLogo() async {
    final file = await ImagePicker()
        .pickImage(source: ImageSource.gallery, maxWidth: 400);
    if (file == null) return;
    final codec = await ui.instantiateImageCodec(await file.readAsBytes());
    design.logo = (await codec.getNextFrame()).image;
    onChanged();
  }

  Widget _swatches(BuildContext context, String title, List<Color> colors,
      Color selected, ValueChanged<Color> pick) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Row(
        children: [
          SizedBox(width: 56, child: Text(title)),
          for (final color in colors)
            Semantics(
              button: true,
              selected: color == selected,
              label: '$title ${colors.indexOf(color) + 1}',
              child: GestureDetector(
                onTap: () {
                  pick(color);
                  onChanged();
                },
                child: Container(
                  width: 34,
                  height: 34,
                  margin: const EdgeInsets.only(right: AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      width: color == selected ? 3 : 1,
                      color: color == selected
                          ? AppColors.accentTextOf(context)
                          : AppColors.borderOf(context),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      title: const Text('Aspeto',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: AppSpacing.md),
      shape: const Border(),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<QrShape>(
          segments: const [
            ButtonSegment(value: QrShape.square, label: Text('Quadrado')),
            ButtonSegment(value: QrShape.rounded, label: Text('Suave')),
            ButtonSegment(value: QrShape.dots, label: Text('Pontos')),
          ],
          selected: {design.shape},
          onSelectionChanged: (s) {
            design.shape = s.first;
            onChanged();
          },
        ),
        _swatches(context, 'Código', _foregrounds, design.fg,
            (c) => design.fg = c),
        _swatches(context, 'Fundo', _backgrounds, design.bg,
            (c) => design.bg = c),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Moldura'),
          value: design.frame,
          onChanged: (v) {
            design.frame = v;
            onChanged();
          },
        ),
        if (design.frame)
          TextFormField(
            initialValue: design.label,
            maxLength: 24,
            decoration:
                const InputDecoration(labelText: 'Texto da moldura (opcional)'),
            onChanged: (v) {
              design.label = v;
              onChanged();
            },
          ),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: _pickLogo,
              icon: const Icon(Icons.image_outlined),
              label: Text(
                  design.logo == null ? 'Juntar logótipo' : 'Trocar logótipo'),
            ),
            if (design.logo != null)
              TextButton(
                onPressed: () {
                  design.logo = null;
                  onChanged();
                },
                child: const Text('Remover'),
              ),
          ],
        ),
      ],
    );
  }
}

/// Partilha com a posição do ecrã (obrigatória no iPad).
Rect? shareOrigin(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
}
