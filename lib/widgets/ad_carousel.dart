import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../controllers/app_settings_controller.dart';
import '../services/api_service.dart';
import '../services/app_content.dart';
import '../theme/app_tokens.dart';
import 'google_banner.dart';

/// Carrossel de publicidade por baixo do cabeçalho. Mostra os anúncios da posição
/// indicada e os do carrossel geral; vazio se não houver nenhum.
class AdCarousel extends StatefulWidget {
  const AdCarousel(this.placement, {super.key});

  final String placement;

  static const general = 'app_all';

  /// Proporção de cada formato do Google Ads (os mesmos nomes da administração).
  static const formats = <String, double>{
    'billboard': 970 / 250,
    'leaderboard': 728 / 90,
    'mobile_large': 320 / 100,
    'medium': 300 / 250,
  };

  static List<Map> adsFor(List<Map<String, dynamic>> items, String placement) =>
      [
        for (final ad in items)
          if (ad['placement'] == general || ad['placement'] == placement) ad,
      ];

  @override
  State<AdCarousel> createState() => _AdCarouselState();
}

class _AdCarouselState extends State<AdCarousel> {
  static const _interval = Duration(seconds: 5);

  final _controller = PageController();
  Timer? _timer;
  int _page = 0;
  int _count = 0;

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// Só há rotação quando há mais do que um anúncio.
  void _schedule(int count) {
    if (count == _count) return;
    _count = count;
    _timer?.cancel();
    _timer = count < 2
        ? null
        : Timer.periodic(_interval, (_) {
            if (!_controller.hasClients) return;
            _controller.animateToPage(
              (_page + 1) % _count,
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeInOut,
            );
          });
  }

  Future<void> _open(Map ad) async {
    await ApiService.instance.postJson('/api/ads/${ad['id']}/click', const {});
    final link = Uri.tryParse('${ad['link_url'] ?? ''}');
    if (link == null || link.scheme != 'https') return;
    await launchUrl(link, mode: LaunchMode.externalApplication);
  }

  static const formats = AdCarousel.formats;

  Widget _slide(Map ad) {
    var image = '${ad['image_url'] ?? ''}';
    if (image.startsWith('/')) {
      image = '${AppSettingsController.instance.apiBaseUrl}$image';
    }
    final title = Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Text(
          '${ad['title']}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
    return Semantics(
      label: 'Publicidade: ${ad['title']}',
      button: true,
      child: Material(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(ad),
          child: image.startsWith('http')
              ? Ink.image(
                  image: NetworkImage(image),
                  // Com formato escolhido, a imagem aparece inteira.
                  fit: formats.containsKey(ad['format'])
                      ? BoxFit.contain
                      : BoxFit.cover,
                  onImageError: (_, _) {},
                )
              : title,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppContent.instance,
      builder: (context, _) {
        final ads = AdCarousel.adsFor(
          AppContent.instance.adItems,
          widget.placement,
        );
        _schedule(ads.length);
        if (ads.isEmpty) return const GoogleBanner();
        final current = _page < ads.length ? _page : 0;
        // A caixa segue o formato do primeiro anúncio que o tenha.
        final ratio = ads
            .map((ad) => formats[ad['format']])
            .firstWhere((r) => r != null, orElse: () => 2)!;
        final own = Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: AppSpacing.md, bottom: 2),
                child: Text(
                  'Publicidade',
                  style: TextStyle(
                    fontSize: 10,
                    color: AppColors.mutedOf(context),
                  ),
                ),
              ),
              AspectRatio(
                aspectRatio: ratio,
                child: PageView.builder(
                  controller: _controller,
                  itemCount: ads.length,
                  onPageChanged: (page) => setState(() => _page = page),
                  itemBuilder: (_, index) => _slide(ads[index]),
                ),
              ),
              if (ads.length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < ads.length; i++)
                        Container(
                          width: 7,
                          height: 7,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i == current
                                ? AppColors.accentTextOf(context)
                                : AppColors.borderOf(context),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
        return Column(children: [own, const GoogleBanner()]);
      },
    );
  }
}
