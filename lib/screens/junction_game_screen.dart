import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/traffic_sign_repository.dart';
import '../models/traffic_sign.dart';
import '../scene/junction.dart';
import '../scene/junction_text.dart';
import '../services/app_settings_service.dart';
import '../services/fx.dart';
import '../widgets/junction_view.dart';
import '../widgets/tx_widgets.dart';

/// "Kim önce geçer?": araçlara geçiş sırasıyla dokunulur.
class JunctionGameScreen extends StatefulWidget {
  const JunctionGameScreen({super.key, this.random, this.rounds = 8});
  final Random? random;
  final int rounds;

  @override
  State<JunctionGameScreen> createState() => _JunctionGameScreenState();
}

class _JunctionGameScreenState extends State<JunctionGameScreen> with TickerProviderStateMixin {
  late List<Junction> _rounds;
  Map<String, TrafficSignInfo> _signs = const {};
  int _index = 0, _clean = 0;
  bool _slip = false, _done = false;
  final _gone = <Mover>{};
  final _drive = <Mover, AnimationController>{};
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final _siren = AnimationController(vsync: this, duration: const Duration(seconds: 4));
  Mover? _shaking;
  String _message = '';
  bool _good = true;

  String get _lang => AppSettingsService.instance.locale;
  JunctionText get _text => JunctionText(_lang);
  String _t(String tr, String nl, String de, String en) => switch (_lang) { 'nl' => nl, 'de' => de, 'en' => en, _ => tr };
  Junction get _j => _rounds[_index];
  bool get _cleared => _gone.length == _j.movers.length;

  @override
  void initState() {
    super.initState();
    _deal();
    unawaited(TrafficSignRepository().load().then((all) {
      if (mounted) setState(() => _signs = junctionSigns(all));
    }, onError: (Object e) => debugPrint("Levhalar yüklenemedi: $e")));
  }

  void _deal() {
    _rounds = JunctionCatalog.pick(AppSettingsService.instance.countryId, widget.rounds, random: widget.random ?? Random());
    _index = 0;
    _clean = 0;
    _done = false;
    _enter();
  }

  void _enter() {
    for (final c in _drive.values) {
      c.dispose();
    }
    _drive.clear();
    _gone.clear();
    _slip = false;
    _message = '';
    _shaking = null;
    _j.movers.any((m) => m.kind == Kind.ambulance) ? _siren.repeat() : _siren.stop();
  }

  @override
  void dispose() {
    for (final c in _drive.values) {
      c.dispose();
    }
    _shake.dispose();
    _siren.dispose();
    super.dispose();
  }

  void _tap(Mover m) {
    if (_gone.contains(m)) return;
    final reason = _text.blocked(_j, m, _gone);
    if (reason != null) {
      Fx.wrong();
      setState(() {
        _slip = true;
        _good = false;
        _shaking = m;
        _message = reason;
      });
      _shake.forward(from: 0);
      return;
    }
    Fx.correct();
    final still = MediaQuery.disableAnimationsOf(context);
    final c = _drive[m] = AnimationController(vsync: this, duration: Duration(milliseconds: m.kind == Kind.pedestrian ? 1900 : 1500));
    still ? c.value = 1 : c.forward();
    // Neden önce geçtiği: onu bekleyen biri varsa kuralı yaz.
    String? why;
    for (final o in _j.movers) {
      if (o == m || _gone.contains(o)) continue;
      final w = _j.waits(o, m);
      if (w != null) why ??= _text.why(_j, o, m, w);
    }
    setState(() {
      _good = true;
      _gone.add(m);
      _message = why ?? (_cleared ? _message : _text.free);
      if (_cleared && !_slip) _clean++;
    });
  }

  void _next() {
    if (_index + 1 >= _rounds.length) {
      _siren.stop();
      Fx.play(_clean * 4 >= _rounds.length * 3 ? Sfx.win : Sfx.pass);
      setState(() => _done = true);
    } else {
      setState(() {
        _index++;
        _enter();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(_t('Kim önce geçer?', 'Wie gaat eerst?', 'Wer fährt zuerst?', 'Who goes first?'))),
        body: SafeArea(child: _rounds.isEmpty ? const SizedBox() : _done ? _result() : _game()),
      );

  Widget _game() => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
          child: Row(children: [
            Text('${_index + 1}/${_rounds.length}', style: const TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(width: 10),
            Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: (_index + (_cleared ? 1 : 0)) / _rounds.length, minHeight: 6, backgroundColor: Colors.white10, color: TxColors.red))),
            const SizedBox(width: 10),
            const Icon(Icons.star_rounded, size: 20, color: TxColors.gold),
            Text(' $_clean', style: const TextStyle(color: TxColors.gold, fontWeight: FontWeight.w900)),
          ]),
        ),
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth > c.maxHeight * 1.15;
            final scene = Padding(padding: EdgeInsets.fromLTRB(12, 0, wide ? 6 : 12, wide ? 12 : 0), child: ClipRRect(borderRadius: BorderRadius.circular(22), child: _scene()));
            final panel = _panel();
            return wide
                ? Row(children: [Expanded(flex: 6, child: scene), Expanded(flex: 5, child: panel)])
                : Column(children: [SizedBox(height: min(c.maxWidth * .92, c.maxHeight * .54), child: scene), Expanded(child: panel)]);
          }),
        ),
      ]);

  Widget _scene() => LayoutBuilder(builder: (context, c) {
        final size = c.biggest;
        JunctionPainter painter() => JunctionPainter(_j, {for (final e in _drive.entries) e.key: Curves.easeIn.transform(e.value.value)},
            signs: _signs, shaking: _shaking, shake: _shake.value, clock: _siren.value * 4);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final m = painter().hit(d.localPosition, size, _gone);
            if (m != null) _tap(m);
          },
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: Listenable.merge([_shake, _siren, ..._drive.values]),
              builder: (_, _) => CustomPaint(size: size, painter: painter()),
            ),
          ),
        );
      });

  Widget _panel() => ListView(key: ValueKey('$_index$_cleared'), padding: const EdgeInsets.fromLTRB(16, 14, 16, 16), children: [
        Text(_gone.isEmpty && _message.isEmpty ? _t('Geçiş sırasıyla dokun', 'Tik in de juiste volgorde', 'Tippe in der richtigen Reihenfolge', 'Tap them in the right order') : _cleared ? _t(_slip ? 'Tamam, sırayı gördün' : 'Doğru sıra!', _slip ? 'Klaar, dit is de volgorde' : 'Goede volgorde!', _slip ? 'Fertig, so ist die Reihenfolge' : 'Richtige Reihenfolge!', _slip ? 'Done, that is the order' : 'Right order!') : _t('Şimdi kim geçer?', 'Wie mag nu?', 'Wer darf jetzt?', 'Who goes now?'),
            style: const TextStyle(fontSize: 21, height: 1.2, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final m in _j.movers) _chip(m)]),
        if (_message.isNotEmpty) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: TxCard(
              color: _good ? const Color(0xFF0B2A22) : const Color(0xFF2A1117),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(_good ? Icons.check_circle_rounded : Icons.pan_tool_rounded, size: 21, color: _good ? TxColors.green : TxColors.red),
                const SizedBox(width: 10),
                Expanded(child: Text(_message, style: const TextStyle(fontSize: 15, height: 1.4, fontWeight: FontWeight.w600))),
              ]),
            ),
          ),
        ],
        if (_cleared) ...[
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: _next, child: Text(_index + 1 == _rounds.length ? _t('Sonucu gör', 'Bekijk resultaat', 'Ergebnis ansehen', 'See result') : _t('Sonraki kavşak', 'Volgend kruispunt', 'Nächste Kreuzung', 'Next junction')))),
        ],
        const SizedBox(height: 14),
        Text(_text.describe(_j), style: const TextStyle(fontSize: 15, height: 1.45, color: Color(0xFFC8D2E2))),
      ]);

  Widget _chip(Mover m) {
    final gone = _gone.contains(m), at = _gone.toList().indexOf(m) + 1;
    final color = switch (m.kind) { Kind.car => Color(JunctionPainter.paints[m.paint]!), Kind.bike => TxColors.green, Kind.pedestrian => const Color(0xFFFF7A1A), Kind.tram => const Color(0xFFF2C230), Kind.ambulance => const Color(0xFF4DA3FF) };
    return Semantics(
      button: true,
      enabled: !gone,
      label: gone ? '${_text.title(m)}, $at' : _text.title(m),
      excludeSemantics: true,
      child: InkWell(
        onTap: gone ? null : () => _tap(m),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(color: gone ? TxColors.surface : TxColors.surface2, borderRadius: BorderRadius.circular(14), border: Border.all(color: gone ? Colors.white10 : color, width: 1.6)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (gone)
              Container(width: 24, height: 24, alignment: Alignment.center, decoration: const BoxDecoration(color: TxColors.green, shape: BoxShape.circle), child: Text('$at', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF06251A))))
            else
              Icon(switch (m.kind) { Kind.car => Icons.directions_car_rounded, Kind.bike => Icons.pedal_bike_rounded, Kind.pedestrian => Icons.directions_walk_rounded, Kind.tram => Icons.tram_rounded, Kind.ambulance => Icons.emergency_rounded }, size: 24, color: color),
            const SizedBox(width: 8),
            Text(_text.title(m), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: gone ? TxColors.muted : Colors.white)),
          ]),
        ),
      ),
    );
  }

  Widget _result() {
    final n = _rounds.length, great = _clean * 4 >= n * 3;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: TxCard(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(great ? Icons.emoji_events_rounded : Icons.alt_route_rounded, color: TxColors.gold, size: 64),
              const SizedBox(height: 10),
              Text('$_clean / $n', style: const TextStyle(fontSize: 36, height: 1.1, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text(_t('kavşağı hiç hata yapmadan geçirdin', 'kruispunten zonder fout opgelost', 'Kreuzungen ohne Fehler gelöst', 'junctions cleared without a mistake'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: Color(0xFFC8D2E2))),
              const SizedBox(height: 18),
              SizedBox(width: double.infinity, child: FilledButton(onPressed: () => setState(_deal), child: Text(_t('Yeni tur', 'Nieuwe ronde', 'Neue Runde', 'New round')))),
              const SizedBox(height: 6),
              TextButton(onPressed: () => Navigator.of(context).maybePop(), child: Text(_t('Derslere dön', 'Terug naar lessen', 'Zurück zu den Lektionen', 'Back to lessons'))),
            ]),
          ),
        ),
      ),
    );
  }
}
