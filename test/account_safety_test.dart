import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:teorix/services/session_guard.dart';

void main() {
  test('only a revoked session signs the phone out, never a network error', () {
    expect(SessionGuard.isReplacedError(const AuthException('x', statusCode: '403', code: 'session_not_found')), isTrue);
    expect(SessionGuard.isReplacedError(const AuthException('x', statusCode: '500')), isFalse);
    expect(SessionGuard.isReplacedError(Exception('offline')), isFalse);
  });
}
