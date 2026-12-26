import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'entitlement_service.dart';
import 'supabase_service.dart';

/// One account, one phone: signing in ends the account's sessions on every
/// other device. The replaced phone notices within [checkEvery] (or as soon as
/// it is opened), signs out locally and keeps its local study progress.
class SessionGuard with WidgetsBindingObserver {
  SessionGuard._();
  static final instance = SessionGuard._();
  static const checkEvery = Duration(seconds: 30);

  /// Set by the app shell; explains why the user was signed out.
  VoidCallback? onReplaced;

  StreamSubscription<AuthState>? _sub;
  Timer? _timer;
  bool _checking = false;

  void start() {
    final client = SupabaseService.client;
    if (client == null || _sub != null) return;
    WidgetsBinding.instance.addObserver(this);
    _sub = client.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.signedIn && SupabaseService.signedInPermanently) {
        unawaited(_endOtherSessions());
      }
    }, onError: (_) {});
    _timer = Timer.periodic(checkEvery, (_) => check());
    unawaited(check());
  }

  void stop() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _sub = null;
    _timer?.cancel();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(check());
  }

  Future<void> _endOtherSessions() async {
    try {
      await SupabaseService.client?.auth.signOut(scope: SignOutScope.others);
    } catch (_) {
      // Offline: the next sign-in repeats it.
    }
  }

  /// Only an explicit "this session no longer exists" answer signs out;
  /// network errors never do.
  static bool isReplacedError(Object error) => error is AuthException && error.code == 'session_not_found';

  Future<void> check() async {
    final client = SupabaseService.client;
    final foreground = WidgetsBinding.instance.lifecycleState;
    if (client == null || _checking || !SupabaseService.signedInPermanently) return;
    if (foreground != null && foreground != AppLifecycleState.resumed) return;
    _checking = true;
    try {
      await client.auth.getUser();
    } catch (error) {
      if (isReplacedError(error)) await _signOutHere(client);
    } finally {
      _checking = false;
    }
  }

  Future<void> _signOutHere(SupabaseClient client) async {
    await EntitlementService.instance.detachAccountIdentity();
    try {
      await client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
    onReplaced?.call();
  }
}
