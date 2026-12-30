import 'dart:math';

/// İki telefondaki çalışmayı birleştirir. [base] iki tarafın son ortak hâlidir:
/// onunla karşılaştırınca hangi tarafın ne eklediği, neyi sildiği anlaşılır.
/// Ortak hâl yoksa hiçbir taraf silinmez, sayaçlarda büyük olan kalır.
class ProgressMerge {
  ProgressMerge._();

  static Map<String, dynamic> merge(Map<String, dynamic> local, Map<String, dynamic> cloud, [Map<String, dynamic>? base]) {
    final details = _latest(_map(local['answerDetails']), _map(cloud['answerDetails']));
    final wrongs = _set(local['wrongs'], cloud['wrongs'], base?['wrongs'], base != null)
      // Son cevabı doğru olan soru yanlışlar listesinde kalmaz.
      ..removeWhere((id) => _map(details[id])['correct'] == true);
    final cloudAhead = _num(_map(cloud['stats'])['answered']) > _num(_map(local['stats'])['answered']);
    Object? setting(String key) {
      final l = local[key], c = cloud[key];
      if (c == null) return base != null && _same(l, base[key]) ? c : l;
      if (base != null) return _same(l, base[key]) ? c : l;
      return l == null || cloudAhead ? c : l;
    }

    return {
      ...cloud,
      ...local,
      'stats': _counters(local['stats'], cloud['stats'], base?['stats']),
      'categoryStats': _nested(local['categoryStats'], cloud['categoryStats'], base?['categoryStats']),
      'lessonStats': _nested(local['lessonStats'], cloud['lessonStats'], base?['lessonStats']),
      'dailySolved': _counters(local['dailySolved'], cloud['dailySolved'], base?['dailySolved']),
      'completedLessons': _set(local['completedLessons'], cloud['completedLessons'], base?['completedLessons'], base != null).toList()..sort(),
      'favorites': _set(local['favorites'], cloud['favorites'], base?['favorites'], base != null).toList()..sort(),
      'wrongs': wrongs.toList()..sort(),
      'notes': _notes(_map(local['notes']), _map(cloud['notes']), base == null ? null : _map(base['notes'])),
      'answerDetails': details,
      'examHistory': _history(local['examHistory'], cloud['examHistory'], base?['examHistory'], 100),
      'studyHistory': _history(local['studyHistory'], cloud['studyHistory'], base?['studyHistory'], 150),
      'dailyGoal': setting('dailyGoal'),
      'examDate': setting('examDate'),
      'studyPlan': setting('studyPlan'),
    };
  }

  static Map<String, dynamic> _map(Object? v) => v is Map ? {for (final e in v.entries) '${e.key}': e.value} : {};
  static List<dynamic> _list(Object? v) => v is List ? v : const [];
  static int _num(Object? v) => v is num ? v.toInt() : 0;
  static bool _same(Object? a, Object? b) => '$a' == '$b';

  /// Ortak hâl varsa iki tarafın artışı toplanır, yoksa büyük olan alınır.
  static Map<String, int> _counters(Object? l, Object? c, Object? b) {
    final local = _map(l), cloud = _map(c), base = b == null ? null : _map(b);
    return {
      for (final k in {...local.keys, ...cloud.keys})
        k: base == null ? max(_num(local[k]), _num(cloud[k])) : max(0, _num(cloud[k]) + _num(local[k]) - _num(base[k])),
    }..removeWhere((k, v) => v == 0 && !local.containsKey(k));
  }

  static Map<String, dynamic> _nested(Object? l, Object? c, Object? b) {
    final local = _map(l), cloud = _map(c), base = b == null ? null : _map(b);
    final out = <String, dynamic>{};
    for (final k in {...local.keys, ...cloud.keys}) {
      final row = _counters(local[k], cloud[k], base == null ? null : base[k] ?? const {});
      if (row.values.any((v) => v > 0)) out[k] = {'correct': row['correct'] ?? 0, 'wrong': row['wrong'] ?? 0};
    }
    return out;
  }

  static Set<String> _set(Object? l, Object? c, Object? b, bool hasBase) {
    final local = {for (final v in _list(l)) '$v'}, cloud = {for (final v in _list(c)) '$v'};
    if (!hasBase) return {...local, ...cloud};
    final base = {for (final v in _list(b)) '$v'};
    return {...local, ...cloud}..removeWhere((v) => base.contains(v) && !(local.contains(v) && cloud.contains(v)));
  }

  static Map<String, dynamic> _latest(Map<String, dynamic> local, Map<String, dynamic> cloud) {
    final all = {...cloud};
    for (final e in local.entries) {
      final other = all[e.key];
      if (other == null || _at(e.value, 'updatedAt').compareTo(_at(other, 'updatedAt')) >= 0) all[e.key] = e.value;
    }
    if (all.length <= 1200) return all;
    final sorted = all.entries.toList()..sort((a, b) => _at(b.value, 'updatedAt').compareTo(_at(a.value, 'updatedAt')));
    return Map.fromEntries(sorted.take(1200));
  }

  static String _at(Object? row, String key) => '${_map(row)[key] ?? ''}';

  static Map<String, dynamic> _notes(Map<String, dynamic> local, Map<String, dynamic> cloud, Map<String, dynamic>? base) {
    final out = <String, dynamic>{};
    for (final k in {...local.keys, ...cloud.keys}) {
      final l = local[k]?.toString(), c = cloud[k]?.toString(), b = base?[k]?.toString();
      final String? v;
      if (l == c) {
        v = l;
      } else if (base != null && l == b) {
        v = c;
      } else if (base != null && c == b) {
        v = l;
      } else if (l == null || c == null) {
        v = l ?? c;
      } else {
        // İki telefonda da değişmiş: ikisi de kalır.
        v = l.contains(c) ? l : c.contains(l) ? c : '$l\n\n$c';
      }
      if (v != null && v.isNotEmpty) out[k] = v;
    }
    return out;
  }

  static List<dynamic> _history(Object? l, Object? c, Object? b, int limit) {
    String id(Object? row) => '${_map(row)['id'] ?? _at(row, 'completedAt')}';
    final local = {for (final r in _list(l)) id(r): r}, cloud = {for (final r in _list(c)) id(r): r};
    final base = {for (final r in _list(b)) id(r)};
    final rows = {...cloud, ...local}.entries.where((e) => !base.contains(e.key) || (local.containsKey(e.key) && cloud.containsKey(e.key)) || local.length >= limit || cloud.length >= limit).map((e) => e.value).toList();
    rows.sort((a, b) => _at(b, 'completedAt').compareTo(_at(a, 'completedAt')));
    return rows.take(limit).toList();
  }
}
