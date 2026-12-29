import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/theme.dart';
import 'screens/home_shell.dart';
import 'screens/country_language_screen.dart';
import 'screens/auth_choice_screen.dart';
import 'screens/password_recovery_screen.dart';
import 'screens/plan_setup_screen.dart';
import 'screens/profile_name_screen.dart';
import 'screens/tour_screen.dart';
import 'services/app_settings_service.dart';
import 'services/session_guard.dart';
import 'services/supabase_service.dart';
import 'widgets/update_prompt.dart';

class TeoriXApp extends StatefulWidget {
  const TeoriXApp({super.key});

  @override
  State<TeoriXApp> createState() => _TeoriXAppState();
}

class _TeoriXAppState extends State<TeoriXApp> {
  StreamSubscription<AuthState>? _authSubscription;
  bool passwordRecovery = false;
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    SessionGuard.instance.onReplaced = _explainReplaced;
    SessionGuard.instance.start();
    final client = SupabaseService.client;
    if (client != null) {
      _authSubscription = client.auth.onAuthStateChange.listen(
        (data) {
          if (!mounted) return;
          if (data.event == AuthChangeEvent.passwordRecovery) {
            setState(() => passwordRecovery = true);
          }
        },
        onError: (_) {},
      );
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    SessionGuard.instance.stop();
    super.dispose();
  }

  void _explainReplaced() {
    final context = _navigatorKey.currentContext;
    if (context == null) return;
    String t(String tr, String nl, String de, String en) => switch (AppSettingsService.instance.locale) { 'nl' => nl, 'de' => de, 'en' => en, _ => tr };
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('Hesabın başka bir telefonda açıldı', 'Je account is op een andere telefoon geopend', 'Dein Konto wurde auf einem anderen Handy geöffnet', 'Your account was opened on another phone')),
        content: Text(t(
          'Güvenliğin için hesabın aynı anda yalnız bir telefonda açık kalır. Bu cihazdaki çalışmaların silinmedi. Giriş sana ait değilse tekrar giriş yapıp parolanı değiştir.',
          'Voor je veiligheid blijft je account op één telefoon tegelijk actief. Je voortgang op dit apparaat is bewaard. Was jij dit niet? Log opnieuw in en wijzig je wachtwoord.',
          'Zu deiner Sicherheit bleibt dein Konto nur auf einem Handy gleichzeitig aktiv. Dein Fortschritt auf diesem Gerät bleibt erhalten. Warst du das nicht? Melde dich erneut an und ändere dein Passwort.',
          'For your security your account stays open on one phone at a time. Your progress on this device was kept. If this was not you, sign in again and change your password.',
        )),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(t('Tamam', 'Oké', 'OK', 'OK')))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsService.instance;
    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) => MaterialApp(
        navigatorKey: _navigatorKey,
        debugShowCheckedModeBanner: false,
        title: 'TeoriX',
        theme: buildTeoriXTheme(),
        builder: (context, child) => UpdatePrompt(child: child ?? const SizedBox.shrink()),
        home: passwordRecovery
            ? PasswordRecoveryScreen(
                onDone: () {
                  if (mounted) setState(() => passwordRecovery = false);
                },
              )
            : AnimatedSwitcher(duration: const Duration(milliseconds: 280), child: _firstStep(settings)),
      ),
    );
  }

  /// İlk giriş sırası: 3D tur, hesap ya da misafir, isim, ülke, kişisel plan.
  Widget _firstStep(AppSettingsService settings) {
    if (!settings.tourSeen) return const TourScreen(key: ValueKey('tour'), onboarding: true);
    if (!settings.accountChoiceComplete) return const AuthChoiceScreen(key: ValueKey('account'));
    if (settings.profileName.isEmpty) return const ProfileNameScreen(key: ValueKey('name'), onboarding: true);
    if (!settings.onboardingComplete) return const CountryLanguageScreen(key: ValueKey('country'), onboarding: true);
    if (!settings.planAsked) return const PlanSetupScreen(key: ValueKey('plan'), onboarding: true);
    return HomeShell(key: ValueKey('shell-${settings.countryId}-${settings.locale}-${settings.contentLocale}'));
  }
}
