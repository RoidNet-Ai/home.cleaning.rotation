import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_shared.dart';
import '../upgrade/pro_store.dart';
import 'ad_config.dart';
import 'ads_init.dart';

/// A native ad inside the rooms list, clearly labelled as an ad.
/// Collapses to nothing until a creative has actually loaded, so no fill
/// leaves no empty box or reserved space. Pro removes it entirely.
class NativeAdCard extends StatefulWidget {
  const NativeAdCard({super.key});

  @override
  State<NativeAdCard> createState() => _NativeAdCardState();
}

class _NativeAdCardState extends State<NativeAdCard> {
  NativeAd? _ad;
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
      _retryTimer?.cancel();
      _retryTimer = Timer(const Duration(seconds: 5), () {
        if (mounted && !ProStore.instance.pro) _start();
      });
      return;
    }
    if (!mounted || ProStore.instance.pro) return;
    await _load();
  }

  Future<void> _load() async {
    if (_loading || !mounted || ProStore.instance.pro) return;
    _loading = true;
    final ad = NativeAd(
      adUnitId: AdConfig.nativeUnitId,
      request: AdRequest(nonPersonalizedAds: AdConfig.nonPersonalized),
      nativeTemplateStyle: NativeTemplateStyle(
        templateType: TemplateType.medium,
      ),
      listener: NativeAdListener(
        onAdLoaded: (_) {
          _loading = false;
          _retrySeconds = 2;
          debugPrint('${AdsInit.logTag}: native loaded');
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          _loading = false;
          debugPrint(
            '${AdsInit.logTag}: native failed ${error.code} ${error.message} '
            'retry=${_retrySeconds}s',
          );
          ad.dispose();
          if (identical(_ad, ad)) _ad = null;
          if (mounted) setState(() => _loaded = false);
          final wait = _retrySeconds;
          _retrySeconds = wait >= 64 ? 64 : wait * 2;
          _retryTimer?.cancel();
          _retryTimer = Timer(Duration(seconds: wait), () {
            if (mounted && !ProStore.instance.pro) _load();
          });
        },
      ),
    );
    _ad = ad;
    debugPrint('${AdsInit.logTag}: native requesting ${AdConfig.nativeUnitId}');
    try {
      await ad.load();
    } catch (e) {
      _loading = false;
      debugPrint('${AdsInit.logTag}: native load threw $e');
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
    if (ProStore.instance.pro) return const SizedBox.shrink();
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Text(
              context.l.adLabel,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          SizedBox(height: 320, child: AdWidget(ad: ad)),
        ],
      ),
    );
  }
}
