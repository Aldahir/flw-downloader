import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

enum QrShape { square, rounded, dots }

/// Aspeto do código (formas, cores, moldura e logótipo).
class QrDesign {
  QrShape shape = QrShape.square;
  Color fg = const Color(0xFF111827);
  Color bg = Colors.white;
  bool frame = false;
  String label = '';
  ui.Image? logo;
}

/// Matriz do código; lança se o texto não couber.
List<List<bool>> qrMatrix(String text, {bool strong = false}) {
  final image = QrImage(QrCode(
    payload: QrPayload.fromString(text),
    errorCorrectLevel:
        strong ? QrErrorCorrectLevel.high : QrErrorCorrectLevel.medium,
  ));
  final n = image.moduleCount;
  return [
    for (var r = 0; r < n; r++) [for (var c = 0; c < n; c++) image.isDark(r, c)],
  ];
}

/// Aviso quando as cores dificultam a leitura.
String? readabilityWarning(Color fg, Color bg) {
  final a = fg.computeLuminance(), b = bg.computeLuminance();
  if ((math.max(a, b) + 0.05) / (math.min(a, b) + 0.05) < 3) {
    return 'Pouco contraste: o código pode não ser lido.';
  }
  return a > b
      ? 'Código claro em fundo escuro: alguns leitores não o reconhecem.'
      : null;
}

const _margin = 3.0;

/// Altura a dividir pela largura do desenho.
double qrAspect(int modules, QrDesign design) {
  final side = modules + _margin * 2;
  return (side + (_hasLabel(design) ? 5 : 0)) / side;
}

bool _hasLabel(QrDesign d) => d.frame && d.label.trim().isNotEmpty;

void paintQr(Canvas canvas, double width, List<List<bool>> m, QrDesign d) {
  final n = m.length;
  final side = n + _margin * 2;
  final unit = width / side;
  final height = width * qrAspect(n, d);
  final fill = Paint()..color = d.fg;
  final back = Paint()..color = d.bg;

  canvas.save();
  canvas.scale(unit);
  final full = Rect.fromLTWH(0, 0, side, height / unit);
  if (d.frame) {
    canvas.drawRRect(
        RRect.fromRectAndRadius(full, const Radius.circular(2)), fill);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(0.8, 0.8, side - 1.6, side - 1.6),
            const Radius.circular(1.4)),
        back);
  } else {
    canvas.drawRect(full, back);
  }

  final logoSpan = d.logo == null ? 0 : math.max(3, (n * 0.22).floor()) | 1;
  final lo = (n - logoSpan) ~/ 2;
  bool hidden(int r, int c) =>
      logoSpan > 0 &&
      r >= lo - 1 && r <= lo + logoSpan &&
      c >= lo - 1 && c <= lo + logoSpan;
  bool finder(int r, int c) =>
      (r < 7 && c < 7) || (r < 7 && c >= n - 7) || (r >= n - 7 && c < 7);

  RRect box(double x, double y, double s, double radius) =>
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, s, s), Radius.circular(radius));
  final outer = switch (d.shape) {
    QrShape.square => 0.0,
    QrShape.rounded => 1.6,
    QrShape.dots => 3.5,
  };
  for (final (fr, fc) in [(0, 0), (0, n - 7), (n - 7, 0)]) {
    final x = _margin + fc, y = _margin + fr;
    canvas.drawDRRect(box(x, y, 7, outer),
        box(x + 1, y + 1, 5, math.max(0, outer - 1)), fill);
    canvas.drawRRect(box(x + 2, y + 2, 3, outer / 2.2), fill);
  }

  for (var r = 0; r < n; r++) {
    for (var c = 0; c < n; c++) {
      if (!m[r][c] || finder(r, c) || hidden(r, c)) continue;
      final x = _margin + c, y = _margin + r;
      switch (d.shape) {
        case QrShape.square:
          canvas.drawRect(Rect.fromLTWH(x, y, 1.02, 1.02), fill);
        case QrShape.rounded:
          canvas.drawRRect(box(x + 0.04, y + 0.04, 0.92, 0.3), fill);
        case QrShape.dots:
          canvas.drawCircle(Offset(x + 0.5, y + 0.5), 0.46, fill);
      }
    }
  }

  final logo = d.logo;
  if (logo != null) {
    final at = _margin + lo - 0.5, size = logoSpan + 1.0;
    canvas.drawRRect(box(at, at, size, 0.8), back);
    paintImage(
      canvas: canvas,
      rect: Rect.fromLTWH(at + 0.4, at + 0.4, size - 0.8, size - 0.8),
      image: logo,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
    );
  }
  canvas.restore();

  if (_hasLabel(d)) {
    final painter = TextPainter(
      text: TextSpan(
        text: d.label.trim(),
        style: TextStyle(
            color: d.bg, fontSize: unit * 2.6, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: 1,
      ellipsis: '…',
    )..layout(minWidth: width, maxWidth: width);
    painter.paint(
        canvas, Offset(0, width + (height - width - painter.height) / 2));
  }
}

Future<Uint8List> qrPng(List<List<bool>> matrix, QrDesign design,
    {int size = 1024}) async {
  final recorder = ui.PictureRecorder();
  paintQr(Canvas(recorder), size.toDouble(), matrix, design);
  final picture = recorder.endRecording();
  final image = await picture.toImage(
      size, (size * qrAspect(matrix.length, design)).round());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  return data!.buffer.asUint8List();
}

class QrPainter extends CustomPainter {
  QrPainter(this.matrix, this.design);
  final List<List<bool>> matrix;
  final QrDesign design;

  @override
  void paint(Canvas canvas, Size size) =>
      paintQr(canvas, size.width, matrix, design);

  // O desenho é alterado no próprio objeto, por isso repinta sempre.
  @override
  bool shouldRepaint(QrPainter old) => true;
}
