import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_settings_service.dart';
import 'notification_service.dart';
import 'supabase_service.dart';

/// Release metadata published in the `app_releases` table.
///
/// TeoriX is distributed through Google Play, so updates are always installed
/// by the store. The app never downloads or installs APK files itself
/// (Google Play "Device and Network Abuse" policy).
class AppRelease {
  final String versionName;
  final int versionCode;
  final String title;
  final String notes;
  final String? storeUrl;
  final bool mandatory;
  const AppRelease({
    required this.versionName,
    required this.versionCode,
    required this.title,
    required this.notes,
    this.storeUrl,
    required this.mandatory,
  });

  factory AppRelease.fromMap(Map<String, dynamic> m) => AppRelease(
        versionName: (m['version_name'] ?? '').toString(),
        versionCode: int.tryParse('${m['version_code']}') ?? 0,
        title: (m['title'] ?? 'Yeni sürüm hazır').toString(),
        notes: (m['notes'] ?? '').toString(),
        storeUrl: m['store_url']?.toString(),
        mandatory: m['mandatory'] == true,
      );
}

class AppUpdateService extends ChangeNotifier {
  AppUpdateService._();
  static final instance = AppUpdateService._();
  static const _lastCheckKey = 'update_last_check_v1';
  static const _channel = MethodChannel('com.senshilabs.teorix/app_update');
  static const _defaultStoreUrl = 'market://details?id=com.senshilabs.teorix';

  bool checking = false;
  String currentVersion = '';
  int currentBuild = 0;
  DateTime? lastCheck;
  AppRelease? available;
  String? error;

  String _t(String tr, String nl, String de, String en) => switch (AppSettingsService.instance.locale) {
        'nl' => nl,
        'de' => de,
        'en' => en,
        _ => tr,
      };

  Future<void> initialize({bool checkOnStart = true}) async {
    final prefs = await SharedPreferences.getInstance();
    final stamp = prefs.getInt(_lastCheckKey);
    if (stamp != null) lastCheck = DateTime.fromMillisecondsSinceEpoch(stamp);
    try {
      final info = await PackageInfo.fromPlatform();
      currentVersion = info.version;
      currentBuild = int.tryParse(info.buildNumber) ?? 0;
    } catch (_) {}
    notifyListeners();
    if (checkOnStart && !kIsWeb) {
      unawaited(Future<void>.delayed(const Duration(seconds: 4), () => checkForUpdates(background: true)));
    }
  }

  Future<AppRelease?> checkForUpdates({bool background = false}) async {
    if (kIsWeb || checking) return available;
    final client = SupabaseService.client;
    if (client == null) {
      if (!background) {
        error = _t('Güncelleme sunucusuna bağlanılamadı.', 'Kan updateserver niet bereiken.', 'Updateserver nicht erreichbar.', 'Could not reach update server.');
      }
      notifyListeners();
      return null;
    }
    checking = true;
    error = null;
    notifyListeners();
    try {
      final data = await client
          .from('app_releases')
          .select()
          .eq('platform', 'android')
          .eq('channel', 'stable')
          .eq('active', true)
          .order('version_code', ascending: false)
          .limit(1)
          .maybeSingle();
      lastCheck = DateTime.now();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_lastCheckKey, lastCheck!.millisecondsSinceEpoch);
      available = data == null ? null : AppRelease.fromMap(Map<String, dynamic>.from(data));
      if (available != null && available!.versionCode <= currentBuild) available = null;
      if (available != null && background) {
        await NotificationService.instance.showUpdateAvailable(available!.versionName, available!.notes);
      }
      return available;
    } catch (_) {
      if (!background) {
        error = _t('Güncelleme kontrolü başarısız oldu.', 'Updatecontrole mislukt.', 'Updateprüfung fehlgeschlagen.', 'Update check failed.');
      }
      return null;
    } finally {
      checking = false;
      notifyListeners();
    }
  }

  Future<void> openStore([AppRelease? release]) async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod<String>('openStore', {'url': release?.storeUrl ?? _defaultStoreUrl});
    } catch (_) {
      error = _t('Play Store açılamadı.', 'Play Store kon niet worden geopend.', 'Play Store konnte nicht geöffnet werden.', 'Could not open Play Store.');
      notifyListeners();
    }
  }
}
