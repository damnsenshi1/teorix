import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import '../core/app_config.dart';
import 'app_settings_service.dart';
import 'app_update_service.dart';
import 'notification_service.dart';

const updateTaskName = 'teorix_update_check';

/// True when a release should raise a notification: newer than the installed
/// build and not announced before.
bool shouldNotifyRelease({required int releaseBuild, required int installedBuild, required int lastNotifiedBuild}) =>
    releaseBuild > installedBuild && releaseBuild > lastNotifiedBuild;

@pragma('vm:entry-point')
void updateBackgroundDispatcher() {
  Workmanager().executeTask((task, _) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      await checkReleaseInBackground();
    } catch (_) {
      // Next periodic run tries again.
    }
    return true;
  });
}

Future<void> checkReleaseInBackground() async {
  final uri = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/app_releases').replace(queryParameters: {
    'select': 'version_name,version_code,title,notes',
    'platform': 'eq.android',
    'channel': 'eq.${AppUpdateService.releaseChannel}',
    'active': 'eq.true',
    'order': 'version_code.desc',
    'limit': '1',
  });
  final res = await http.get(uri, headers: {'apikey': AppConfig.supabasePublishableKey}).timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) return;
  final rows = jsonDecode(res.body);
  if (rows is! List || rows.isEmpty) return;
  final release = AppRelease.fromMap(Map<String, dynamic>.from(rows.first as Map));
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final info = await PackageInfo.fromPlatform();
  if (!shouldNotifyRelease(
    releaseBuild: release.versionCode,
    installedBuild: int.tryParse(info.buildNumber) ?? 0,
    lastNotifiedBuild: prefs.getInt(AppUpdateService.notifiedBuildKey) ?? 0,
  )) {
    return;
  }
  await AppSettingsService.instance.initialize();
  await NotificationService.instance.showUpdateAvailable(release.versionName, release.notes);
  await prefs.setInt(AppUpdateService.notifiedBuildKey, release.versionCode);
}

/// Direct (sideload) builds only: Google Play updates its own installs.
Future<void> scheduleUpdateChecks() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android || !AppUpdateService.directChannel) return;
  try {
    await Workmanager().initialize(updateBackgroundDispatcher);
    await Workmanager().registerPeriodicTask(
      updateTaskName,
      updateTaskName,
      frequency: const Duration(hours: 1),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  } catch (_) {
    // The check on app start still works without the background task.
  }
}
