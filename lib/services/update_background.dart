import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../core/app_config.dart';
import 'app_update_service.dart';

/// Registers the hourly Android check (UpdateCheckWorker.kt) that notifies about
/// a new build even while the app is closed. Direct (sideload) builds only:
/// Google Play updates its own installs.
Future<void> scheduleUpdateChecks() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android || !AppUpdateService.directChannel) return;
  try {
    await const MethodChannel('com.senshilabs.teorix/app_update').invokeMethod<void>('scheduleUpdateChecks', {
      'url': '${AppConfig.supabaseUrl}/rest/v1/app_releases?select=version_name,version_code,notes'
          '&platform=eq.android&channel=eq.${AppUpdateService.releaseChannel}&active=eq.true&order=version_code.desc&limit=1',
      'key': AppConfig.supabasePublishableKey,
      'prefKey': 'flutter.${AppUpdateService.notifiedBuildKey}',
    });
  } catch (_) {
    // The check on app start still works without the background job.
  }
}
