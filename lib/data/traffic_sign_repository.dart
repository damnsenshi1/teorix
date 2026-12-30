import 'dart:convert';
import 'package:flutter/services.dart';
import '../models/traffic_sign.dart';
import '../models/country_profile.dart';
import '../services/app_settings_service.dart';
import '../services/remote_content_service.dart';
import '../services/content_translation_service.dart';

class TrafficSignRepository {
  Future<List<TrafficSignInfo>> load({CountryProfile? profile}) async {
    final active = profile ?? AppSettingsService.instance.country;
    final remote = await RemoteContentService.instance.loadPack(
      countryId: active.id, type: 'traffic_signs', locale: active.primaryLocale,
    );
    final list = remote ??
        (jsonDecode(await rootBundle.loadString(
          'assets/data/traffic_signs_${active.assetSuffix}.json',
        )) as List<dynamic>);
    return list.map((e) => TrafficSignInfo.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  /// Levhanın yazılarını içerik diline çevirir. Çeviri telefonda yapılır ve
  /// zaman alır; yalnız ekranda okunacak levhalar için çağrılır.
  Future<TrafficSignInfo> localize(TrafficSignInfo sign, {CountryProfile? profile}) async {
    final source = (profile ?? AppSettingsService.instance.country).primaryLocale, target = AppSettingsService.instance.contentLocale;
    final t = ContentTranslationService.instance;
    if (source == target || !t.supported) return sign;
    Future<String> tr(String v) => t.translate(v, source: source, target: target);
    return TrafficSignInfo(
      id: sign.id,
      group: await tr(sign.group),
      name: await tr(sign.name),
      meaning: await tr(sign.meaning),
      shape: sign.shape,
      symbol: sign.symbol,
      memoryTip: await tr(sign.memoryTip),
      art: sign.art,
      code: sign.code,
    );
  }
}
