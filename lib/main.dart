import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'screens/intro_screen.dart';
import 'services/app_settings_service.dart';
import 'services/app_update_service.dart';
import 'services/entitlement_service.dart';
import 'services/notification_service.dart';
import 'services/supabase_service.dart';
import 'services/update_background.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF07101F),
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  // Yalnız telefondaki ayarlar beklenir; ağ isteyen işler açılış sahnesinin arkasında yapılır.
  await AppSettingsService.instance.initialize();
  runApp(const Boot());
}

/// Hazırlık sürerken 3D açılışı gösterir, ikisi de bitince uygulamaya geçer.
class Boot extends StatefulWidget {
  const Boot({super.key});
  @override
  State<Boot> createState() => _BootState();
}

class _BootState extends State<Boot> {
  bool _ready = false, _intro = AppSettingsService.instance.intro;
  late final Future<void> _prepare = _start();

  @override
  void initState() {
    super.initState();
    unawaited(_prepare);
  }

  Future<void> _start() async {
    await SupabaseService.initialize();
    // Üyelik durumu ağ yavaşsa uygulamayı bekletmez; son bilinen durum geçerlidir.
    await Future.wait([
      EntitlementService.instance.initialize().timeout(const Duration(seconds: 4), onTimeout: () {}),
      NotificationService.instance.initialize(),
      AppUpdateService.instance.initialize(checkOnStart: true),
    ]).then((_) {}, onError: (Object e) => debugPrint('Açılış hazırlığı: $e'));
    if (mounted) setState(() => _ready = true);
    unawaited(scheduleUpdateChecks());
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.ltr,
        child: ColoredBox(
          color: const Color(0xFF07101F),
          child: Stack(fit: StackFit.expand, children: [
            // Şifre yenileme bağlantısı açılış oynarken de yakalansın diye altta kurulur.
            if (_ready) TickerMode(enabled: !_intro, child: const TeoriXApp()),
            if (_intro) IntroScreen(ready: _prepare, onDone: () => setState(() => _intro = false)),
          ]),
        ),
      );
}
