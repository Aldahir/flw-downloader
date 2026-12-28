import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flw_downloader/qr/qr_render.dart';
import 'package:flw_downloader/qr/qr_types.dart';
import 'package:flw_downloader/views/qr_form_view.dart';

QrType type(String id) => qrTypes.firstWhere((t) => t.id == id);

void main() {
  test('cada tipo gera um conteúdo que o leitor reconhece', () {
    final samples = <String, (Map<String, Object?>, String)>{
      'url': ({'url': 'exemplo.com/a'}, 'url'),
      'text': ({'text': 'olá'}, 'text'),
      'wifi': ({'ssid': 'Casa;1', 'pass': 'a:b'}, 'wifi'),
      'vcard': ({'first': 'Ana', 'org': 'A, B'}, 'vcard'),
      'whatsapp': ({'phone': '+244 923 000 000'}, 'url'),
      'email': ({'to': 'a@b.co', 'subject': 'x y'}, 'email'),
      'sms': ({'phone': '923000000', 'msg': 'oi: tudo'}, 'sms'),
      'call': ({'phone': '923 000 000'}, 'tel'),
      'event': ({'title': 'Festa', 'start': DateTime(2027, 1, 2, 18)}, 'event'),
      'geo': ({'lat': '-8,83', 'lng': '13.23'}, 'geo'),
      'media': ({'url': 'youtu.be/x'}, 'url'),
    };
    expect(samples.keys.toSet(), qrTypes.map((t) => t.id).toSet());
    for (final MapEntry(:key, value: (values, kind)) in samples.entries) {
      final text = type(key).build(values);
      expect(interpretQr(text).kind, kind, reason: key);
      expect(qrMatrix(text).length, greaterThanOrEqualTo(21));
    }
    final wifi = interpretQr(type('wifi').build(samples['wifi']!.$1));
    expect(wifi.rows.first.$2, 'Casa;1');
    expect(wifi.copy, 'a:b');
  });

  test('campos em falta ou inválidos são recusados', () {
    for (final t in qrTypes) {
      expect(() => t.build({}), throwsA(isA<QrFieldError>()), reason: t.id);
    }
    expect(() => type('geo').build({'lat': '91', 'lng': '0'}),
        throwsA(isA<QrFieldError>()));
    expect(() => type('url').build({'url': 'dl'}), throwsA(isA<QrFieldError>()));
    expect(() => type('url').build({'url': 'javascript://x'}),
        throwsA(isA<QrFieldError>()));
  });

  test('lote numera com zeros e protege o CSV', () {
    final items = buildBatch('b-{n}', '8', '10');
    expect(items.map((i) => i.$2), ['b-08', 'b-09', 'b-10']);
    expect(batchCsv([('1', '=1+1')]), contains('"\'=1+1"'));
    for (final bad in [('x', '1', '2'), ('{n}', '3', '1'), ('{n}', '1', '9999')]) {
      expect(() => buildBatch(bad.$1, bad.$2, bad.$3),
          throwsA(isA<QrFieldError>()));
    }
  });

  testWidgets('a imagem PNG é gerada', (tester) async {
    await tester.runAsync(() async {
      final design = QrDesign()
        ..shape = QrShape.dots
        ..frame = true
        ..label = 'LÊ-ME';
      final png = await qrPng(qrMatrix('https://exemplo.com'), design, size: 300);
      expect(png.sublist(1, 4), 'PNG'.codeUnits);
    });
  });

  testWidgets('o formulário mostra o código ao escrever', (tester) async {
    await tester.pumpWidget(MaterialApp(home: QrFormView(type: type('url'))));
    expect(find.text('O teu código aparece aqui.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'exemplo.com');
    await tester.pump();
    expect(find.text('O teu código aparece aqui.'), findsNothing);
  });
}
