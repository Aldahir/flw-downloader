import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../services/app_content.dart';
import '../theme/app_tokens.dart';

/// Banner do Google AdMob (320×100). Só em Android e só quando a administração
/// configurou um bloco; a quem tem plano pago o servidor não o envia.
class GoogleBanner extends StatefulWidget {
  const GoogleBanner({super.key});

  @override
  State<GoogleBanner> createState() => _GoogleBannerState();
}

class _GoogleBannerState extends State<GoogleBanner> {
  /// Bloco de teste do Google: em desenvolvimento nunca se pedem anúncios a sério.
  static const _testUnit = 'ca-app-pub-3940256099942544/6300978111';
  static Future<bool>? _ready;

  BannerAd? _ad;
  String _unit = '';
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    AppContent.instance.addListener(_update);
    _update();
  }

  @override
  void dispose() {
    AppContent.instance.removeListener(_update);
    _ad?.dispose();
    super.dispose();
  }

  /// Pede o consentimento (obrigatório em alguns países) antes de ligar o SDK.
  static Future<bool> _prepare() async {
    final asked = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () =>
          ConsentForm.loadAndShowConsentFormIfRequired((_) => asked.complete()),
      (_) => asked.complete(),
    );
    await asked.future;
    if (!await ConsentInformation.instance.canRequestAds()) return false;
    await MobileAds.instance.initialize();
    return true;
  }

  Future<void> _update() async {
    if (kIsWeb || !Platform.isAndroid) return;
    final configured = AppContent.instance.googleBanner;
    final unit = configured.isEmpty || !kDebugMode ? configured : _testUnit;
    if (unit == _unit) return;
    _unit = unit;
    _ad?.dispose();
    _ad = null;
    if (mounted) setState(() => _loaded = false);
    if (unit.isEmpty || !await (_ready ??= _prepare())) return;
    if (!mounted || unit != _unit) return;
    _ad = BannerAd(
      adUnitId: unit,
      size: AdSize.largeBanner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
          if (identical(ad, _ad)) _ad = null;
        },
      ),
    )..load();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (ad == null || !_loaded) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Center(
        child: SizedBox(
          width: ad.size.width.toDouble(),
          height: ad.size.height.toDouble(),
          child: AdWidget(ad: ad),
        ),
      ),
    );
  }
}
