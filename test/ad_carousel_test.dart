import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flw_downloader/services/app_content.dart';
import 'package:flw_downloader/widgets/ad_carousel.dart';

void main() {
  Map<String, dynamic> ad(int id, String placement) => {
        'id': id,
        'placement': placement,
        'title': 'Anúncio $id',
        'image_url': '',
        'link_url': '',
      };

  testWidgets('junta os anúncios do ecrã e os gerais e vai rodando',
      (tester) async {
    AppContent.instance.adItems = [
      ad(1, 'app_all'),
      ad(2, 'home_banner'),
      ad(3, 'downloads_banner'),
    ];
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: AdCarousel('home_banner'))));
    expect(find.text('Anúncio 1'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Anúncio 2'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Anúncio 1'), findsOneWidget); // o 3 é de outro ecrã

    await tester.pumpWidget(const SizedBox());
    AppContent.instance.adItems = const [];
  });
}
