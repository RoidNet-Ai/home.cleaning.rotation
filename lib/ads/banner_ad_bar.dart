import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../upgrade/pro_store.dart';
import 'ad_config.dart';
import 'ads_init.dart';

/// Adaptive banner that sits directly ABOVE the bottom navigation bar.
/// Collapses to zero height until an ad actually loads (no blank box),
/// retries with exponential backoff 2s -> 30s on no-fill, and disappears
/// entirely for Pro.
class BannerAdBar extends StatefulWidget {
  const BannerAdBar({super.key});

  @override
  State<BannerAdBar> createState() => _BannerAdBarState();
}

class _BannerAdBarState extends State<BannerAdBar> {
  BannerAd? _ad;
  bool _loaded = false;
  bool _loading = false;
  int _retrySeconds = 2;
  Timer? _retryTimer;

  @override
  void initState() {
    super.initState();
    ProStore.instance.addListener(_onProChanged);
    _start();
  }

  void _onProChanged() {
    if (!mounted) return;
    if (ProStore.instance.pro) {
      _retryTimer?.cancel();
      _ad?.dispose();
      setState(() {
        _ad = null;
        _loaded = false;
      });
    } else {
      _start();
    }
  }

  Future<void> _start() async {
    if (_loading || _loaded || kIsWeb || ProStore.instance.pro) return;
    if (!await AdsInit.whenReady()) {
      // A slow or failed consent step must not kill the banner for the
      // whole session (1.1.0+4 never retried, so on a slow network the
      // banner simply never appeared). Keep retrying with backoff.
      debugPrint('${AdsInit.logTag}: banner waiting for ads init, retrying');
      _retryTimer?.cancel();
      _retryTimer = Timer(const Duration(seconds: 5), () {
        if (mounted && !ProStore.instance.pro) _start();
      });
      return;
    }
    if (!mounted || ProStore.instance.pro) return;
    await _load();
  }

  bool get _routeCurrent => ModalRoute.of(context)?.isCurrent ?? true;

  Future<void> _load() async {
    if (_loading || !mounted) return;
    if (!_routeCurrent) {
      // A covered shell banner must not compete with the visible page's
      // banner for the same unit (double requests -> throttling/no-fill,
      // so neither appeared). Wait until this route is on top again.
      _retryTimer?.cancel();
      _retryTimer = Timer(const Duration(seconds: 3), () {
        if (mounted && !ProStore.instance.pro && !_loaded) _load();
      });
      return;
    }
    _loading = true;
    // Fixed standard banner (320x50): always fully visible above the slim
    // bottom bar, never a tall adaptive creative eating the screen or
    // getting clipped by the system navigation area.
    const size = AdSize.banner;
    final ad = BannerAd(
      adUnitId: AdConfig.bannerUnitId,
      size: size,
      request: AdRequest(nonPersonalizedAds: AdConfig.nonPersonalized),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          _loading = false;
          _retrySeconds = 2;
          debugPrint(
            '${AdsInit.logTag}: banner loaded ${(ad as BannerAd).size.width}x${ad.size.height} '
            '${ad.responseInfo?.loadedAdapterResponseInfo?.adSourceName}',
          );
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          _loading = false;
          debugPrint(
            '${AdsInit.logTag}: banner failed ${error.code} ${error.message} retry=${_retrySeconds}s',
          );
          ad.dispose();
          if (identical(_ad, ad)) _ad = null;
          if (mounted) setState(() => _loaded = false);
          final wait = _retrySeconds;
          _retrySeconds = wait >= 30 ? 30 : wait * 2;
          _retryTimer?.cancel();
          _retryTimer = Timer(Duration(seconds: wait), () {
            if (mounted && !ProStore.instance.pro) _load();
          });
        },
      ),
    );
    _ad = ad;
    debugPrint('${AdsInit.logTag}: banner requesting ${AdConfig.bannerUnitId}');
    try {
      await ad.load();
    } catch (e) {
      _loading = false;
      debugPrint('${AdsInit.logTag}: banner load threw $e');
    }
  }

  @override
  void dispose() {
    ProStore.instance.removeListener(_onProChanged);
    _retryTimer?.cancel();
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (ProStore.instance.pro || !_routeCurrent) {
      return const SizedBox.shrink();
    }
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    return Container(
      alignment: Alignment.center,
      width: double.infinity,
      height: ad.size.height.toDouble(),
      child: SizedBox(
        width: ad.size.width.toDouble(),
        height: ad.size.height.toDouble(),
        child: AdWidget(ad: ad),
      ),
    );
  }
}
