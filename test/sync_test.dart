// Bulut yedeği: iki telefon birbirinin çalışmasını silmez.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teorix/services/local_progress_service.dart';
import 'package:teorix/services/progress_merge.dart';
import 'package:teorix/services/sync_service.dart';

class _Cloud implements BackupStore {
  Map<String, dynamic>? data;
  int stamp = 0, writes = 0;
  bool offline = false;

  /// Yazmadan hemen önce bir kez çalışır: öbür telefon araya girer.
  void Function()? race;

  @override
  Future<CloudCopy?> read(String country) async {
    if (offline) throw Exception('offline');
    return data == null ? null : (payload: jsonDecode(jsonEncode(data)) as Map<String, dynamic>, updatedAt: '$stamp');
  }

  @override
  Future<bool> write(String country, Map<String, dynamic> payload, {String? seen}) async {
    final r = race;
    race = null;
    r?.call();
    if (seen != null && seen != '$stamp') return false;
    put(payload);
    writes++;
    return true;
  }

  void put(Map<String, dynamic> payload) {
    data = jsonDecode(jsonEncode(payload)) as Map<String, dynamic>;
    stamp++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final progress = LocalProgressService();
  late _Cloud cloud;

  /// Telefon değiştirir gibi yerel kaydı değiştirir.
  final phones = <String, Map<String, Object>>{};
  String current = 'A';
  Future<void> phone(String name) async {
    final prefs = await SharedPreferences.getInstance();
    phones[current] = {for (final k in prefs.getKeys()) k: prefs.get(k)!};
    current = name;
    await prefs.clear();
    for (final e in (phones[name] ?? const <String, Object>{}).entries) {
      switch (e.value) {
        case final int v: await prefs.setInt(e.key, v);
        case final bool v: await prefs.setBool(e.key, v);
        case final String v: await prefs.setString(e.key, v);
        case final List<Object?> v: await prefs.setStringList(e.key, v.cast<String>());
      }
    }
  }

  Future<void> solve(String prefix, int right, [int wrong = 0]) async {
    for (var i = 0; i < right + wrong; i++) {
      await progress.markAnswer('$prefix$i', i < right, category: 'Trafik ve Cevre', lessonId: 'l1', selectedIndex: i < right ? 0 : 1, correctIndex: 0);
    }
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    phones.clear();
    current = 'A';
    cloud = _Cloud();
    SyncService.debugStore = (cloud, 'u1');
  });
  tearDown(() => SyncService.debugStore = null);

  test('iki telefonda çözülen sorular toplanır', () async {
    await solve('a', 10, 2);
    await SyncService.autoBackup();
    await phone('B');
    await SyncService.syncAfterSignIn();
    expect((await progress.stats())['answered'], 12, reason: 'boş telefon yedeği alır');
    // İki telefon da çevrimdışıyken ayrı ayrı çalışır.
    await solve('b', 5);
    await progress.toggleFavorite('fb');
    await progress.setLessonCompleted('dersB', true);
    await phone('A');
    await solve('c', 3, 1);
    await progress.toggleFavorite('fa');
    await SyncService.autoBackup();
    await phone('B');
    await SyncService.autoBackup();
    for (final name in ['A', 'B']) {
      await phone(name);
      await SyncService.autoBackup();
      expect(await progress.stats(), {'examCount': 0, 'correct': 18, 'wrong': 3, 'answered': 21}, reason: name);
      expect(await progress.favoriteIds(), {'fa', 'fb'});
      expect(await progress.completedLessonIds(), {'dersB'});
      expect((await progress.categoryStats())['Trafik ve Cevre'], {'correct': 18, 'wrong': 3});
      expect(await progress.wrongIds(), {'a10', 'a11', 'c3'});
      expect(await progress.todaySolved(), 21);
    }
  });

  test('değişiklik yoksa buluta yazmaz, tekrar eşitlemek sayıları büyütmez', () async {
    await solve('a', 4);
    await SyncService.autoBackup();
    for (var i = 0; i < 3; i++) {
      await SyncService.autoBackup();
    }
    expect(cloud.writes, 1);
    expect((await progress.stats())['answered'], 4);
  });

  test('yazma anında öbür telefon araya girerse onun çalışması kaybolmaz', () async {
    await solve('a', 4);
    await SyncService.autoBackup();
    await solve('b', 2);
    cloud.race = () => cloud.put({...cloud.data!, 'stats': {'examCount': 1, 'correct': 14, 'wrong': 0, 'answered': 14}, 'favorites': ['x']});
    await SyncService.autoBackup();
    expect((cloud.data!['stats'] as Map)['answered'], 16);
    expect(await progress.favoriteIds(), {'x'});
  });

  test('silinen favori ve düzelen yanlış öbür telefonda da kalkar', () async {
    await solve('a', 0, 2);
    await progress.toggleFavorite('f');
    await SyncService.autoBackup();
    await phone('B');
    await SyncService.autoBackup();
    await progress.toggleFavorite('f');
    await progress.markAnswer('a0', true, selectedIndex: 0, correctIndex: 0);
    await SyncService.autoBackup();
    await phone('A');
    await SyncService.autoBackup();
    expect(await progress.favoriteIds(), isEmpty);
    expect(await progress.wrongIds(), {'a1'});
  });

  test('iki telefonda da değişen notun ikisi de kalır', () async {
    await progress.saveNote('q', 'eski');
    await SyncService.autoBackup();
    await phone('B');
    await SyncService.autoBackup();
    await progress.saveNote('q', 'telefon B');
    await SyncService.autoBackup();
    await phone('A');
    await progress.saveNote('q', 'telefon A');
    await SyncService.autoBackup();
    expect(await progress.noteFor('q'), allOf(contains('telefon A'), contains('telefon B')));
  });

  test('sıfırlama buluta işler, eski çalışma geri gelmez', () async {
    await solve('a', 9);
    await SyncService.autoBackup();
    await SyncService.resetProgress();
    expect((await progress.stats())['answered'], 0);
    await SyncService.autoBackup();
    expect((await progress.stats())['answered'], 0);
    expect((cloud.data!['stats'] as Map)['answered'] ?? 0, 0);
  });

  test('bağlantı yokken telefondaki çalışmaya dokunulmaz', () async {
    await solve('a', 3);
    cloud.offline = true;
    await SyncService.autoBackup();
    expect(await SyncService.uploadProgress(), contains('Yedeklenemedi'));
    cloud.offline = false;
    expect(await SyncService.restoreProgress(), contains('bulunamadı'));
    expect((await progress.stats())['answered'], 3);
  });

  test('başka hesaba geçince eski hesabın ortak hâli sayılmaz', () async {
    await solve('a', 6);
    await SyncService.autoBackup();
    final other = _Cloud()..put({'stats': {'answered': 2, 'correct': 2, 'wrong': 0, 'examCount': 0}, 'favorites': ['y']});
    SyncService.debugStore = (other, 'u2');
    await SyncService.autoBackup();
    expect((await progress.stats())['answered'], 6);
    expect(await progress.favoriteIds(), {'y'});
  });

  test('1.6.0 yedeği ortak hâl olmadan birleşir, sayılar ikiye katlanmaz', () {
    Map<String, dynamic> s(int n, [String? date]) => {'stats': {'answered': n, 'correct': n}, 'favorites': ['f$n'], 'examDate': date, 'dailyGoal': 20};
    final m = ProgressMerge.merge(s(0), s(250, '2027-01-10'));
    expect((m['stats'] as Map)['answered'], 250);
    expect(m['examDate'], '2027-01-10');
    expect((ProgressMerge.merge(s(300), s(250))['stats'] as Map)['answered'], 300);
  });
}
