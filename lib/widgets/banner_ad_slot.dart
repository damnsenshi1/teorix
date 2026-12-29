import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../services/ad_service.dart';
import '../services/entitlement_service.dart';

class BannerAdSlot extends StatefulWidget {
  const BannerAdSlot({super.key});

  @override
  State<BannerAdSlot> createState() => _BannerAdSlotState();
}

class _BannerAdSlotState extends State<BannerAdSlot> {
  BannerAd? _ad;

  @override
  void initState() {
    super.initState();
    AdService.instance.ready.addListener(_load);
    EntitlementService.instance.addListener(_plan);
    _load();
  }

  bool _asked = false;
  Future<void> _load() async {
    if (_asked || !AdService.instance.ready.value) return;
    _asked = true;
    final ad = await AdService.instance.createBanner();
    if (!mounted) {
      ad?.dispose();
      return;
    }
    setState(() => _ad = ad);
  }

  /// Plus/Pro açılınca ekrandaki reklam hemen kalkar.
  void _plan() {
    if (!EntitlementService.instance.adFree || _ad == null || !mounted) return;
    final old = _ad;
    setState(() => _ad = null);
    old?.dispose();
  }

  @override
  void dispose() {
    AdService.instance.ready.removeListener(_load);
    EntitlementService.instance.removeListener(_plan);
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (ad == null) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      child: SizedBox(
        width: ad.size.width.toDouble(),
        height: ad.size.height.toDouble(),
        child: AdWidget(ad: ad),
      ),
    );
  }
}
