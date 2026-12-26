import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../services/app_settings_service.dart';
import '../services/app_update_service.dart';

/// Slim bar above the app while a direct-channel update is available. It never
/// blocks the screen, so it cannot interrupt a running exam.
class UpdatePrompt extends StatefulWidget {
  final Widget child;
  const UpdatePrompt({super.key, required this.child});

  @override
  State<UpdatePrompt> createState() => _UpdatePromptState();
}

class _UpdatePromptState extends State<UpdatePrompt> with WidgetsBindingObserver {
  final u = AppUpdateService.instance;
  int _hiddenBuild = 0;

  String _t(String tr, String nl, String de, String en) => switch (AppSettingsService.instance.locale) { 'nl' => nl, 'de' => de, 'en' => en, _ => tr };

  @override
  void initState() {
    super.initState();
    u.addListener(_refresh);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    u.removeListener(_refresh);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _refresh() { if (mounted) setState(() {}); }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) u.onResumed();
  }

  @override
  Widget build(BuildContext context) {
    final r = u.available;
    final show = AppUpdateService.directChannel && r != null && (r.mandatory || r.versionCode != _hiddenBuild);
    return Column(children: [
      if (show) _bar(r),
      Expanded(
        child: show
            ? MediaQuery.removePadding(context: context, removeTop: true, child: widget.child)
            : widget.child,
      ),
    ]);
  }

  Widget _bar(AppRelease r) => Material(
        color: TxColors.blue,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.system_update_rounded, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    u.downloading
                        ? _t('Güncelleme iniyor… %${(u.progress * 100).floor()}', 'Update wordt gedownload… ${(u.progress * 100).floor()}%', 'Update wird geladen… ${(u.progress * 100).floor()}%', 'Downloading update… ${(u.progress * 100).floor()}%')
                        : _t('TeoriX ${r.versionName} hazır', 'TeoriX ${r.versionName} is klaar', 'TeoriX ${r.versionName} ist bereit', 'TeoriX ${r.versionName} is ready'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14, decoration: TextDecoration.none),
                  ),
                ),
                if (!u.downloading)
                  TextButton(
                    onPressed: () => u.installOrOpenStore(r),
                    style: TextButton.styleFrom(foregroundColor: TxColors.blue, backgroundColor: Colors.white),
                    child: Text(_t('Güncelle', 'Updaten', 'Aktualisieren', 'Update')),
                  ),
                if (!r.mandatory && !u.downloading)
                  IconButton(
                    onPressed: () => setState(() => _hiddenBuild = r.versionCode),
                    icon: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                  )
                else
                  const SizedBox(width: 8),
              ]),
              if (u.error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4, right: 8, bottom: 4),
                  child: Text(u.error!, style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.3, fontWeight: FontWeight.w500, decoration: TextDecoration.none)),
                ),
            ]),
          ),
        ),
      );
}
