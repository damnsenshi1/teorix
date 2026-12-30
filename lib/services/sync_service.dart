import 'dart:convert';
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;
import 'local_progress_service.dart';
import 'progress_merge.dart';
import 'supabase_service.dart';
import 'app_settings_service.dart';

/// Buluttaki yedek ve kaydedildiği an.
typedef CloudCopy = ({Map<String, dynamic> payload, String updatedAt});

/// Yedeğin durduğu yer. Testte sahtesi kullanılır.
abstract class BackupStore {
  Future<CloudCopy?> read(String country);

  /// [seen] okunan yedeğin zamanıdır. Yedek o arada değiştiyse yazmaz, false döner.
  Future<bool> write(String country, Map<String, dynamic> payload, {String? seen});
}

class _SupabaseBackupStore implements BackupStore {
  _SupabaseBackupStore(this.client, this.uid);
  final SupabaseClient client;
  final String uid;
  static const _wait = Duration(seconds: 15);

  @override
  Future<CloudCopy?> read(String country) async {
    final row = await client.from('user_progress_snapshots').select('payload,updated_at').eq('user_id', uid).eq('country_id', country).maybeSingle().timeout(_wait);
    final payload = row?['payload'];
    return payload is Map ? (payload: Map<String, dynamic>.from(payload), updatedAt: '${row!['updated_at']}') : null;
  }

  @override
  Future<bool> write(String country, Map<String, dynamic> payload, {String? seen}) async {
    final row = {'payload': payload, 'updated_at': DateTime.now().toUtc().toIso8601String()};
    if (seen == null) {
      await client.from('user_progress_snapshots').upsert({'user_id': uid, 'country_id': country, ...row}, onConflict: 'user_id,country_id').timeout(_wait);
      return true;
    }
    final done = await client.from('user_progress_snapshots').update(row).eq('user_id', uid).eq('country_id', country).eq('updated_at', seen).select('updated_at').timeout(_wait);
    return done.isNotEmpty;
  }
}

enum _Sync { done, off, empty }

/// Telefon ile bulut yedeğini birleştirir. Hiçbir taraf öbürünün üstüne
/// yazmaz: iki telefonda çözülen sorular toplanır, notlar ve favoriler kalır.
class SyncService {
  @visibleForTesting
  static (BackupStore, String)? debugStore;

  static (BackupStore, String)? get _store {
    if (debugStore != null) return debugStore;
    final client = SupabaseService.client, uid = client?.auth.currentUser?.id;
    return client == null || uid == null || !SupabaseService.signedInPermanently ? null : (_SupabaseBackupStore(client, uid), uid);
  }

  static const _lastKey = 'cloud_backup_at_v16', _baseKey = 'cloud_base_v17', _undoKey = 'progress_undo_v17';
  static Future<void> _queue = Future.value();

  static String _mark(Map<String, dynamic> snapshot) => jsonEncode(_sorted({...snapshot}..remove('updatedAt')));
  static Object? _sorted(Object? v) => switch (v) {
        Map() => {for (final k in v.keys.map((k) => '$k').toList()..sort()) k: _sorted(v[k])},
        List() => [for (final x in v) _sorted(x)],
        _ => v,
      };

  /// Bu ülkenin son başarılı yedeği.
  static Future<DateTime?> lastBackup() async =>
      DateTime.tryParse((await SharedPreferences.getInstance()).getString('${_lastKey}_${AppSettingsService.instance.countryId}') ?? '');

  static Future<_Sync> _sync({bool restoreOnly = false}) {
    // Aynı anda iki eşitleme çalışmaz; ikincisi birincinin sonucunu görür.
    final run = _queue.then((_) => _syncNow(restoreOnly));
    _queue = run.then((_) {}, onError: (Object _) {});
    return run;
  }

  static Future<_Sync> _syncNow(bool restoreOnly) async {
    final store = _store;
    if (store == null) return _Sync.off;
    final (backup, owner) = store;
    final prefs = await SharedPreferences.getInstance(), progress = LocalProgressService();
    final country = AppSettingsService.instance.countryId, baseKey = '${_baseKey}_$country';
    for (var attempt = 0; attempt < 4; attempt++) {
      final cloud = await backup.read(country);
      if (cloud == null && restoreOnly) return _Sync.empty;
      final base = _readBase(prefs.getString(baseKey), owner, cloud);
      final local = await progress.exportSnapshot();
      if (AppSettingsService.instance.countryId != country) return _Sync.off;
      final merged = cloud == null ? local : ProgressMerge.merge(local, cloud.payload, base);
      if (cloud == null || _mark(merged) != _mark(cloud.payload)) {
        if (!await backup.write(country, merged, seen: cloud?.updatedAt)) continue;
      }
      if (AppSettingsService.instance.countryId != country) return _Sync.off;
      if (_mark(merged) != _mark(local)) {
        await prefs.setString('${_undoKey}_$country', jsonEncode(local));
        await progress.importSnapshot(merged);
      }
      await prefs.setString(baseKey, jsonEncode({'owner': owner, 'payload': merged}));
      await prefs.setString('${_lastKey}_$country', DateTime.now().toIso8601String());
      return _Sync.done;
    }
    throw StateError('Yedek başka bir telefonda sürekli değişiyor');
  }

  /// Son ortak hâl. Başka hesabınki sayılmaz.
  static Map<String, dynamic>? _readBase(String? raw, String owner, CloudCopy? cloud) {
    if (raw == null) return null;
    try {
      final saved = jsonDecode(raw) as Map<String, dynamic>;
      if (saved['reset'] == true) return cloud?.payload;
      return saved['owner'] == owner ? Map<String, dynamic>.from(saved['payload'] as Map) : null;
    } catch (_) {
      return null;
    }
  }

  /// Giriş yapınca: telefondaki ve hesaptaki çalışma birleşir.
  static Future<void> syncAfterSignIn() => autoBackup();

  /// Kendiliğinden yedek: uygulama arka plana geçince ve çalışma bitince.
  static Future<void> autoBackup() async {
    try {
      await _sync();
    } catch (e) {
      debugPrint('Kendiliğinden yedek atlandı: $e');
    }
  }

  /// Oyuncu ilerlemeyi sıfırladı: silme buluta da işler, yoksa eski çalışma geri gelirdi.
  static Future<void> resetProgress() async {
    final prefs = await SharedPreferences.getInstance(), key = '${_baseKey}_${AppSettingsService.instance.countryId}';
    final base = prefs.getString(key);
    await LocalProgressService().resetProgress();
    if (_store == null) return;
    await prefs.setString(key, base ?? jsonEncode({'reset': true}));
    await autoBackup();
  }

  static Future<String> uploadProgress() async {
    if (debugStore == null && SupabaseService.client == null) return _msg('Bulut yedekleme henüz etkin değil. İlerlemen bu cihazda güvende.','Cloudback-up is nog niet ingesteld. Je voortgang blijft veilig op dit apparaat.','Cloud-Backup ist noch nicht eingerichtet. Dein Fortschritt bleibt auf diesem Gerät sicher.','Cloud backup is not configured yet. Your progress remains safe on this device.');
    final store = _store;
    if (store == null) return _msg('Buluta yedeklemek için önce hesabına giriş yap.','Log eerst in om een cloudback-up te maken.','Melde dich zuerst an, um ein Cloud-Backup zu erstellen.','Sign in first to back up to the cloud.');
    try {
      await _sync();
    } catch (e) {
      debugPrint('Yedeklenemedi: $e');
      return _msg('Yedeklenemedi. İnternetini kontrol edip tekrar dene. İlerlemen bu telefonda duruyor.', 'Back-up mislukt. Controleer je internet en probeer opnieuw. Je voortgang staat nog op dit toestel.', 'Sicherung fehlgeschlagen. Prüfe dein Internet und versuche es erneut. Dein Fortschritt ist noch auf diesem Gerät.', 'Backup failed. Check your internet and try again. Your progress is still on this phone.');
    }
    if (debugStore == null) await _upsertProfile(store.$2);
    return _msg('İlerlemen başarıyla yedeklendi.','Je voortgang is succesvol opgeslagen.','Dein Fortschritt wurde erfolgreich gesichert.','Your progress was backed up successfully.');
  }

  static Future<String> restoreProgress() async {
    if (debugStore == null && SupabaseService.client == null) return _msg('Bulut hesabı henüz etkin değil.','Cloudaccount is nog niet ingesteld.','Cloud-Konto ist noch nicht eingerichtet.','Cloud account is not configured yet.');
    if (_store == null) return _msg('Önce hesabına giriş yap.','Log eerst in.','Melde dich zuerst an.','Sign in first.');
    try {
      return switch (await _sync(restoreOnly: true)) {
        _Sync.empty => _msg('Bu ülke için bulut yedeği bulunamadı.','Geen cloudback-up gevonden voor dit land.','Für dieses Land wurde kein Cloud-Backup gefunden.','No cloud backup was found for this country.'),
        _ => _msg('Yedeğin geri geldi ve bu telefondaki çalışmanla birleşti.','Je back-up is hersteld en samengevoegd met je voortgang op dit toestel.','Dein Backup ist wiederhergestellt und mit dem Fortschritt auf diesem Gerät zusammengeführt.','Your backup was restored and combined with the progress on this phone.'),
      };
    } catch (e) {
      debugPrint('Geri yüklenemedi: $e');
      return _msg('Geri yükleme sırasında bağlantı hatası oluştu.','Er is een verbindingsfout opgetreden tijdens het herstellen.','Beim Wiederherstellen ist ein Verbindungsfehler aufgetreten.','A connection error occurred while restoring.');
    }
  }

  static Future<void> _upsertProfile(String uid) async {
    final client = SupabaseService.client;
    if (client == null) return;
    try {
      await client.from('profiles').upsert({
        'user_id': uid,
        'display_name': AppSettingsService.instance.profileName,
        'ui_locale': AppSettingsService.instance.locale,
        'study_locale': AppSettingsService.instance.contentLocale,
        'active_country_id': AppSettingsService.instance.countryId,
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'user_id');
    } catch (_) {}
  }

  static Future<String> submitQuestionReport({required String questionId, required String reason, required String detail}) async {
    await LocalProgressService().reportQuestion(questionId, reason, detail: detail);
    final client = SupabaseService.client;
    if (client == null) return _msg('Rapor cihazda kaydedildi.','Rapport is op dit apparaat opgeslagen.','Bericht wurde auf diesem Gerät gespeichert.','Report saved on this device.');
    try {
      await client.from('question_reports').insert({
        'user_id': client.auth.currentUser?.id,
        'country_id': AppSettingsService.instance.countryId,
        'question_id': questionId,
        'reason': reason,
        'detail': detail,
        'created_at': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Soru bildirimi gönderilemedi: $e');
      return _msg('Rapor cihazda kaydedildi, bağlantı olmadığı için gönderilemedi.', 'Rapport is op dit toestel opgeslagen, maar kon niet worden verzonden.', 'Der Bericht ist auf diesem Gerät gespeichert, konnte aber nicht gesendet werden.', 'The report was saved on this phone but could not be sent.');
    }
    return _msg('Rapor gönderildi. Teşekkürler.','Rapport verzonden. Bedankt.','Bericht gesendet. Danke.','Report sent. Thank you.');
  }

  static String _msg(String tr, String nl, String de, String en) => switch (AppSettingsService.instance.locale) { 'tr' => tr, 'nl' => nl, 'de' => de, _ => en };
  static String prettyJson(Map<String, dynamic> value) => const JsonEncoder.withIndent('  ').convert(value);
}
