import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:teorix/services/session_guard.dart';
import 'package:teorix/services/sync_service.dart';

void main() {
  Map<String, dynamic> snap(int answered, [int lessons = 0]) => {
        'stats': {'answered': answered},
        'completedLessons': List.generate(lessons, (i) => 'l$i'),
      };

  test('an empty new phone never overwrites the cloud backup', () {
    expect(SyncService.cloudHasMore(snap(250, 12), snap(0)), isTrue);
    expect(SyncService.cloudHasMore(snap(0, 3), snap(0)), isTrue);
    expect(SyncService.cloudHasMore(snap(250), snap(300)), isFalse);
    expect(SyncService.cloudHasMore(const {}, snap(1)), isFalse);
  });

  test('only a revoked session signs the phone out, never a network error', () {
    expect(SessionGuard.isReplacedError(const AuthException('x', statusCode: '403', code: 'session_not_found')), isTrue);
    expect(SessionGuard.isReplacedError(const AuthException('x', statusCode: '500')), isFalse);
    expect(SessionGuard.isReplacedError(Exception('offline')), isFalse);
  });
}
