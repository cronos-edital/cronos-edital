import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../servicos/ad_service.dart';
import '../servicos/admob_ad_unit_ids.dart';

class BannerAdWidget extends StatefulWidget {
  const BannerAdWidget({super.key});

  @override
  State<BannerAdWidget> createState() => _BannerAdWidgetState();
}

class _BannerAdWidgetState extends State<BannerAdWidget> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadBanner());
  }

  Future<void> _loadBanner() async {
    if (_isLoading || _isLoaded || !AdService.instance.isSupportedPlatform) {
      return;
    }

    _isLoading = true;
    await AdService.instance.initialize();

    if (!mounted || !AdService.instance.canRequestAds) {
      _isLoading = false;
      return;
    }

    final adUnitId = AdMobAdUnitIds.androidBannerAdUnitId;
    if (adUnitId == null) {
      debugPrint(
        '[BannerAdWidget] ADMOB_BANNER_AD_UNIT_ID nao configurado para release.',
      );
      _isLoading = false;
      return;
    }

    final bannerAd = BannerAd(
      adUnitId: adUnitId,
      request: const AdRequest(),
      size: AdSize.banner,
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted || !identical(ad, _bannerAd)) return;
          setState(() {
            _isLoaded = true;
            _isLoading = false;
          });
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          if (!mounted || !identical(ad, _bannerAd)) return;
          debugPrint('[BannerAdWidget] Falha ao carregar banner: $error');
          setState(() {
            _bannerAd = null;
            _isLoaded = false;
            _isLoading = false;
          });
        },
      ),
    );

    _bannerAd = bannerAd;

    try {
      await bannerAd.load();
    } catch (error, stackTrace) {
      bannerAd.dispose();
      if (!mounted || !identical(bannerAd, _bannerAd)) return;
      debugPrint('[BannerAdWidget] Erro ao solicitar banner: $error');
      debugPrintStack(stackTrace: stackTrace);
      setState(() {
        _bannerAd = null;
        _isLoaded = false;
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bannerAd = _bannerAd;
    if (!_isLoaded || bannerAd == null) {
      return const SizedBox.shrink();
    }

    return SafeArea(
      top: false,
      child: Center(
        child: SizedBox(
          width: bannerAd.size.width.toDouble(),
          height: bannerAd.size.height.toDouble(),
          child: AdWidget(ad: bannerAd),
        ),
      ),
    );
  }
}
