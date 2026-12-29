import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_settings_service.dart';
import 'notification_service.dart';
import 'supabase_service.dart';

class AppRelease {
  final String versionName;
  final int versionCode;
  final String title;
  final String notes;
  final String? apkUrl;
  final String? storeUrl;
  final String delivery;
  final bool mandatory;
  const AppRelease({required this.versionName, required this.versionCode, required this.title, required this.notes, this.apkUrl, this.storeUrl, required this.delivery, required this.mandatory});

  factory AppRelease.fromMap(Map<String, dynamic> m) => AppRelease(
    versionName: (m['version_name'] ?? '').toString(),
    versionCode: int.tryParse('${m['version_code']}') ?? 0,
    title: (m['title'] ?? 'Yeni sürüm hazır').toString(),
    notes: (m['notes'] ?? '').toString(),
    apkUrl: m['apk_url']?.toString(),
    storeUrl: m['store_url']?.toString(),
    delivery: (m['delivery'] ?? 'direct').toString(),
    mandatory: m['mandatory'] == true,
  );

  /// Same release, delivered through Google Play instead of a direct APK.
  AppRelease forStore() => AppRelease(versionName: versionName, versionCode: versionCode, title: title, notes: notes, storeUrl: storeUrl, delivery: 'store', mandatory: mandatory);
}

class AppUpdateService extends ChangeNotifier {
  AppUpdateService._();
  static final instance = AppUpdateService._();

  /// True only for the `direct` (GitHub beta) build flavor. The `play`
  /// flavor must never download or install APKs (Google Play policy).
  static bool get directChannel => appFlavor == 'direct';

  /// Release list each build follows. Direct builds and Play builds are
  /// published separately, so a phone APK never nags Play Store testers.
  static String get releaseChannel => directChannel ? 'direct' : 'play';
  static const _autoKey = 'update_auto_download_v1';
  static const _wifiKey = 'update_wifi_only_v1';
  static const _lastCheckKey = 'update_last_check_v1';
  static const notifiedBuildKey = 'update_notified_build_v1';
  static const _channel = MethodChannel('com.senshilabs.teorix/app_update');

  bool autoDownload = directChannel;
  bool wifiOnly = false;
  bool checking = false;
  bool downloading = false;
  double progress = 0;
  String currentVersion = '';
  int currentBuild = 0;
  DateTime? lastCheck;
  AppRelease? available;

  /// Fully downloaded APK for [available]; installing only needs one tap.
  String? readyPath;
  bool _waitingForPermission = false;
  String? error;

  String _t(String tr, String nl, String de, String en) => switch (AppSettingsService.instance.locale) { 'nl' => nl, 'de' => de, 'en' => en, _ => tr };

  Future<void> initialize({bool checkOnStart = true}) async {
    final prefs = await SharedPreferences.getInstance();
    autoDownload = prefs.getBool(_autoKey) ?? directChannel;
    wifiOnly = prefs.getBool(_wifiKey) ?? false;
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

  Future<void> setAutoDownload(bool value) async {
    autoDownload = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoKey, value);
    notifyListeners();
  }

  Future<void> setWifiOnly(bool value) async {
    wifiOnly = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_wifiKey, value);
    notifyListeners();
  }

  static const _githubReleases = 'https://api.github.com/repos/damnsenshi1/teorix/releases?per_page=8';

  /// GitHub yayınlarından en yeni APK. Etiket `v1.6.0-29` biçimindedir.
  static AppRelease? newestGithubRelease(Object? body, {required String title}) {
    if (body is! List) return null;
    AppRelease? best;
    for (final r in body.whereType<Map>()) {
      final m = RegExp(r'^v(\d+\.\d+\.\d+)-(\d+)$').firstMatch('${r['tag_name']}');
      if (m == null || r['draft'] == true) continue;
      final code = int.parse(m[2]!);
      final apk = (r['assets'] is List ? r['assets'] as List : const []).whereType<Map>().map((a) => '${a['browser_download_url']}').where((u) => u.startsWith('https://github.com/damnsenshi1/teorix/') && u.endsWith('.apk')).firstOrNull;
      if (apk == null || code <= (best?.versionCode ?? 0)) continue;
      best = AppRelease(versionName: m[1]!, versionCode: code, title: title, notes: '', apkUrl: apk, delivery: 'direct', mandatory: false);
    }
    return best;
  }

  Future<AppRelease?> checkForUpdates({bool background = false}) async {
    if (kIsWeb || checking) return available;
    final client = SupabaseService.client;
    checking = true; error = null; notifyListeners();
    try {
      // Kayıt iki yerden okunur: sunucudaki liste ve (yalnız APK sürümünde) GitHub yayınları.
      // Biri yanıt vermezse öbürü yeter; ikisi de olmazsa hata gösterilir.
      Object? failure;
      AppRelease? found;
      if (client != null) {
        try {
          final data = await client.from('app_releases').select().eq('platform','android').eq('channel',releaseChannel).eq('active',true).order('version_code', ascending:false).limit(1).maybeSingle();
          if (data != null) found = AppRelease.fromMap(Map<String,dynamic>.from(data));
        } catch (e) { failure = e; }
      }
      if (directChannel) {
        try {
          final res = await http.get(Uri.parse(_githubReleases), headers: const {'Accept': 'application/vnd.github+json'}).timeout(const Duration(seconds: 15));
          if (res.statusCode != 200) throw HttpException('GitHub ${res.statusCode}');
          final g = newestGithubRelease(jsonDecode(res.body), title: _t('Yeni sürüm hazır','Nieuwe versie klaar','Neue Version bereit','New version ready'));
          if (g != null && g.versionCode > (found?.versionCode ?? 0)) found = g;
          failure = null;
        } catch (e) { failure ??= found == null ? e : null; }
      }
      if (found == null && failure != null) throw failure;
      lastCheck = DateTime.now();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_lastCheckKey, lastCheck!.millisecondsSinceEpoch);
      available = found;
      if (available != null && !directChannel) available = available!.forStore();
      if (available != null && available!.versionCode <= currentBuild) available = null;
      if (available != null) {
        await NotificationService.instance.requestPermission();
        if (background) {
          // The app is open, so the in-app card is enough; remember the build
          // so the background check does not notify about it again.
          await prefs.setInt(notifiedBuildKey, available!.versionCode);
        }
        if (autoDownload && available!.delivery == 'direct' && (available!.apkUrl?.isNotEmpty ?? false)) {
          unawaited(_download(available!));
        }
      }
      return available;
    } catch (_) {
      if (!background) error = _t('Güncelleme kontrolü başarısız oldu.','Updatecontrole mislukt.','Updateprüfung fehlgeschlagen.','Update check failed.');
      return null;
    } finally { checking = false; notifyListeners(); }
  }

  Future<void> installOrOpenStore(AppRelease release) async {
    if (release.delivery == 'store') {
      try {
        await _channel.invokeMethod<String>('openStore', {'url': release.storeUrl ?? 'market://details?id=com.senshilabs.teorix'});
      } catch (_) {
        error = _t('Play Store açılamadı.','Play Store kon niet worden geopend.','Play Store konnte nicht geöffnet werden.','Could not open Play Store.');
        notifyListeners();
      }
      return;
    }
    await downloadAndInstall(release);
  }

  Future<void> downloadAndInstall(AppRelease release) async {
    if (!directChannel) return;
    if (downloading) return;
    if (await _download(release, manual: true)) await installReady();
  }

  Future<File> _apkFile(AppRelease release) async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/TeoriX-${release.versionName}-${release.versionCode}.apk');
  }

  /// Downloads into a `.part` file and renames it only when complete, so a
  /// half-finished APK is never offered for installation.
  Future<bool> _download(AppRelease release, {bool manual = false}) async {
    if (!directChannel || kIsWeb || downloading || release.apkUrl == null || release.apkUrl!.isEmpty) return false;
    final file = await _apkFile(release);
    if (await file.exists()) {
      readyPath = file.path; notifyListeners();
      return true;
    }
    if (wifiOnly) {
      final networks = await Connectivity().checkConnectivity();
      if (!networks.contains(ConnectivityResult.wifi) && !networks.contains(ConnectivityResult.ethernet)) {
        if (manual) error = _t('Wi‑Fi bekleniyor. Wi‑Fi bağlantısı gelince tekrar deneyebilirsin.','Wachten op wifi. Probeer opnieuw zodra wifi beschikbaar is.','Warte auf WLAN. Versuche es erneut, sobald WLAN verfügbar ist.','Waiting for Wi‑Fi. Try again when Wi‑Fi is available.');
        notifyListeners();
        return false;
      }
    }
    downloading = true; progress = 0; error = null; notifyListeners();
    final client = http.Client();
    IOSink? sink;
    try {
      await _deleteOldApks(file.parent);
      final part = File('${file.path}.part');
      final res = await client.send(http.Request('GET', Uri.parse(release.apkUrl!)));
      if (res.statusCode < 200 || res.statusCode >= 300) throw HttpException('HTTP ${res.statusCode}');
      sink = part.openWrite();
      final total = res.contentLength ?? 0;
      var received = 0;
      var shown = 0;
      await for (final chunk in res.stream.timeout(const Duration(seconds: 45))) {
        sink.add(chunk); received += chunk.length;
        if (total > 0) {
          progress = received / total;
          final pct = (progress * 100).floor();
          if (pct != shown) { shown = pct; notifyListeners(); }
        }
      }
      await sink.flush(); await sink.close(); sink = null;
      if (total > 0 && received != total) throw const HttpException('incomplete');
      await part.rename(file.path);
      progress = 1; readyPath = file.path;
      return true;
    } catch (_) {
      try { await sink?.close(); } catch (_) {}
      if (manual) error = _t('Güncelleme indirilemedi. Bağlantını kontrol edip tekrar dene.','Update kon niet worden gedownload. Controleer je verbinding.','Update konnte nicht heruntergeladen werden. Prüfe deine Verbindung.','Update could not be downloaded. Check your connection and try again.');
      return false;
    } finally { client.close(); downloading = false; notifyListeners(); }
  }

  Future<void> _deleteOldApks(Directory dir) async {
    try {
      await for (final f in dir.list()) {
        final name = f.path.split('/').last;
        if (f is File && name.startsWith('TeoriX-') && (name.endsWith('.apk') || name.endsWith('.part'))) await f.delete();
      }
    } catch (_) {}
  }

  /// Opens Android's installer for the downloaded APK.
  Future<void> installReady() async {
    final path = readyPath;
    if (!directChannel || path == null) return;
    error = null;
    try {
      final result = await _channel.invokeMethod<String>('installApk', {'path': path});
      _waitingForPermission = result == 'permission_required';
      if (_waitingForPermission) {
        error = _t('Android bir kereliğine izin istiyor: açılan ekranda TeoriX için izni aç ve geri dön, kurulum kendiliğinden başlar.','Android vraagt eenmalig toestemming: sta TeoriX toe op het geopende scherm en ga terug; de installatie start vanzelf.','Android fragt einmalig nach der Berechtigung: erlaube TeoriX im geöffneten Bildschirm und gehe zurück, die Installation startet dann von selbst.','Android asks for permission once: allow TeoriX on the screen that opened and come back; installation starts by itself.');
      }
    } catch (_) {
      error = _t('Kurulum ekranı açılamadı. Tekrar dene.','Installatiescherm kon niet worden geopend. Probeer opnieuw.','Installationsbildschirm konnte nicht geöffnet werden. Versuche es erneut.','Could not open the installer. Try again.');
    }
    notifyListeners();
  }

  /// Continues the installation when the user returns from the permission screen.
  Future<void> onResumed() async {
    if (!_waitingForPermission) return;
    _waitingForPermission = false;
    await installReady();
  }
}
