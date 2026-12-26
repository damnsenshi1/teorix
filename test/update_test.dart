import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teorix/services/app_update_service.dart';
import 'package:teorix/services/update_background.dart';
import 'package:teorix/widgets/update_prompt.dart';

void main() {
  test('a new build is announced once and never for older builds', () {
    expect(shouldNotifyRelease(releaseBuild: 27, installedBuild: 26, lastNotifiedBuild: 0), isTrue);
    expect(shouldNotifyRelease(releaseBuild: 27, installedBuild: 26, lastNotifiedBuild: 27), isFalse);
    expect(shouldNotifyRelease(releaseBuild: 26, installedBuild: 26, lastNotifiedBuild: 0), isFalse);
    expect(shouldNotifyRelease(releaseBuild: 28, installedBuild: 26, lastNotifiedBuild: 27), isTrue);
  });

  test('builds without the direct flavor follow the Play list and never self-update', () {
    expect(AppUpdateService.directChannel, isFalse);
    expect(AppUpdateService.releaseChannel, 'play');
    expect(AppUpdateService.instance.autoDownload, isFalse);
  });

  testWidgets('Play builds never show the APK update bar', (tester) async {
    AppUpdateService.instance.available = AppRelease.fromMap(const {'version_name': '9.9.9', 'version_code': 999, 'apk_url': 'https://example.com/a.apk'});
    addTearDown(() => AppUpdateService.instance.available = null);
    await tester.pumpWidget(MaterialApp(builder: (_, c) => UpdatePrompt(child: c!), home: const Text('ana ekran')));
    expect(find.text('ana ekran'), findsOneWidget);
    expect(find.textContaining('9.9.9'), findsNothing);
  });
}
