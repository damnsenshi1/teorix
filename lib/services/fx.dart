import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_settings_service.dart';

enum Sfx { pass, correct, wrong, tick, win, go }

/// Kısa sesler ve titreşim. Telefon sessizdeyse çalmaz, kullanıcının müziğini
/// kesmez; ikisi de Ayarlar'dan kapatılır. Ses hatası uygulamayı etkilemez.
class Fx {
  Fx._();
  static bool _ready = false;
  static final _players = <Sfx, AudioPlayer>{};

  /// Testlerde eklentiye gidilmez.
  static bool enabled = true;

  static Future<void> play(Sfx s, {double volume = .6}) async {
    if (!enabled || kIsWeb || !AppSettingsService.instance.sounds) return;
    try {
      if (!_ready) {
        _ready = true;
        await AudioPlayer.global.setAudioContext(AudioContext(
          android: const AudioContextAndroid(
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.assistanceSonification,
            audioFocus: AndroidAudioFocus.none,
          ),
          iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
        ));
      }
      final p = _players[s] ??= AudioPlayer()..setReleaseMode(ReleaseMode.stop);
      await p.stop();
      await p.play(AssetSource('sounds/${s.name}.mp3'), volume: volume);
    } catch (e) {
      debugPrint('Ses çalınamadı: $e');
    }
  }

  static void stop(Sfx s) => unawaited(_players[s]?.stop().catchError((Object _) {}) ?? Future<void>.value());

  static void _haptic(Future<void> Function() f) {
    if (enabled && AppSettingsService.instance.haptics) unawaited(f().catchError((Object _) {}));
  }

  static void tap() => _haptic(HapticFeedback.selectionClick);
  static void correct() {
    _haptic(HapticFeedback.lightImpact);
    unawaited(play(Sfx.correct));
  }

  static void wrong() {
    _haptic(HapticFeedback.heavyImpact);
    unawaited(play(Sfx.wrong));
  }

  static void win() {
    _haptic(HapticFeedback.mediumImpact);
    unawaited(play(Sfx.win));
  }
}
