import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../core/app_localizations.dart';
import '../core/theme.dart';
import '../services/local_progress_service.dart';
import '../services/notification_service.dart';
import '../services/reminder_planner.dart';
import '../widgets/tx_widgets.dart';

class ReminderScreen extends StatefulWidget {
  const ReminderScreen({super.key});
  @override
  State<ReminderScreen> createState() => _ReminderScreenState();
}

class _ReminderScreenState extends State<ReminderScreen> {
  final progress = LocalProgressService();
  bool enabled = false;
  int hour = 19;
  int minute = 0;
  bool loading = true;
  bool _wanted = false, _saving = false;

  String _t(String tr, String nl, String de, String en) => TxText.pick(tr, nl, de, en);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    enabled = await progress.reminderEnabled();
    hour = await progress.reminderHour();
    minute = await progress.reminderMinute();
    if (mounted) setState(() => loading = false);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    var on = _wanted = enabled;
    // İzin yoksa "kaydedildi" denmez: bildirim zaten gelmezdi.
    if (on && !kIsWeb && !await NotificationService.instance.requestPermission()) on = false;
    await progress.setReminder(enabled: on, hour: hour, minute: minute);
    var count = 0;
    try {
      count = await ReminderPlanner.refresh();
    } catch (e) {
      debugPrint('Hatırlatıcı kurulamadı: $e');
    }
    if (!mounted) return;
    setState(() {
      enabled = on;
      _saving = false;
    });
    final time = '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
    final message = !on && !kIsWeb && _wanted
        ? _t('Bildirim izni kapalı. Telefon ayarlarından TeoriX bildirimlerini açıp tekrar dene.', 'Meldingen staan uit. Zet TeoriX-meldingen aan in de telefooninstellingen en probeer opnieuw.', 'Mitteilungen sind aus. Erlaube TeoriX-Mitteilungen in den Handyeinstellungen und versuche es erneut.', 'Notifications are off. Allow TeoriX notifications in your phone settings and try again.')
        : !on
            ? _t('Hatırlatıcı kapatıldı.', 'Herinnering uitgeschakeld.', 'Erinnerung deaktiviert.', 'Reminder disabled.')
            : count == 0 && !kIsWeb
                ? _t('Hatırlatıcı kurulamadı. Tekrar dene.', 'Herinnering kon niet worden ingesteld. Probeer opnieuw.', 'Erinnerung konnte nicht gestellt werden. Versuche es erneut.', 'The reminder could not be set. Try again.')
                : _t('Her gün saat $time için hatırlatıcı kuruldu.', 'Dagelijkse herinnering ingesteld om $time.', 'Tägliche Erinnerung um $time gestellt.', 'Daily reminder set for $time.');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: hour, minute: minute));
    if (t == null || !mounted) return;
    setState(() { hour = t.hour; minute = t.minute; });
    await _save();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(TxText.t('study_reminders'))),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  TxCard(child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: enabled,
                    onChanged: _saving ? null : (v) { setState(() => enabled = v); _save(); },
                    title: Text(_t('Günlük çalışma bildirimi', 'Dagelijkse studiemelding', 'Tägliche Lernerinnerung', 'Daily study notification'), style: const TextStyle(fontWeight: FontWeight.w900)),
                    subtitle: Text(_t('Mesaj her gün değişir: seri, yanlışlar, sıradaki ders ve sınava kalan güne göre. Çalıştığın gün gelmez.', 'Elke dag een ander bericht: reeks, fouten, volgende les en resterende dagen. Heb je al geoefend, dan komt er niets.', 'Jeden Tag eine andere Nachricht: Serie, Fehler, nächste Lektion und verbleibende Tage. Hast du schon gelernt, kommt keine.', 'The message changes daily: streak, mistakes, next lesson and days left. Nothing is sent on days you already studied.'), style: const TextStyle(color: TxColors.muted)),
                  )),
                  const SizedBox(height: 12),
                  TxCard(child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    enabled: enabled,
                    onTap: enabled ? _pickTime : null,
                    leading: const Icon(Icons.schedule_rounded, color: TxColors.blue),
                    title: Text(_t('Bildirim saati', 'Meldingstijd', 'Erinnerungszeit', 'Notification time'), style: const TextStyle(fontWeight: FontWeight.w900)),
                    subtitle: Text('${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}', style: const TextStyle(color: TxColors.muted)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                  )),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      if (kIsWeb) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_t('Web önizlemede ayar kaydedilir; gerçek zamanlanmış bildirimi Android/iOS cihazda test et.', 'In de webpreview wordt de instelling opgeslagen; test echte geplande meldingen op Android/iOS.', 'In der Webvorschau wird die Einstellung gespeichert; teste echte geplante Mitteilungen auf Android/iOS.', 'The setting is saved in web preview; test real scheduled notifications on Android/iOS.'))));
                        return;
                      }
                      final granted = await NotificationService.instance.requestPermission();
                      if (granted) {
                        await NotificationService.instance.showTest();
                      } else {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_t('Bildirim izni verilmedi.', 'Meldingstoestemming niet gegeven.', 'Mitteilungsberechtigung nicht erteilt.', 'Notification permission was not granted.'))));
                      }
                    },
                    icon: const Icon(Icons.notifications_active_rounded),
                    label: Text(_t('Test Bildirimi Gönder', 'Testmelding sturen', 'Testmitteilung senden', 'Send Test Notification')),
                  ),
                  const SizedBox(height: 14),
                  Text(_t('Xiaomi, Oppo ve benzeri telefonlarda bildirim gelmiyorsa telefon ayarlarından TeoriX için “Otomatik başlatma”yı aç.', 'Krijg je op Xiaomi, Oppo of vergelijkbare toestellen geen melding, zet dan “Automatisch starten” aan voor TeoriX.', 'Kommt auf Xiaomi, Oppo oder ähnlichen Handys keine Mitteilung, erlaube TeoriX den „Autostart“.', 'If no notification arrives on Xiaomi, Oppo or similar phones, allow “Autostart” for TeoriX in the phone settings.'), style: const TextStyle(color: TxColors.muted, fontSize: 14, height: 1.4)),
                ],
              ),
      );
}
