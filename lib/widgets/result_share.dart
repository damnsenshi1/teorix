import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/app_localizations.dart';
import '../core/theme.dart';
import '../models/country_profile.dart';
import '../services/app_settings_service.dart';
import 'plan_view.dart';
import 'tx_widgets.dart';

/// Paylaşılan sonuç kartı. Gerçek bir ehliyete benzetilmez; deneme olduğu yazar.
class ResultCard extends StatelessWidget {
  const ResultCard({super.key, required this.profile, required this.correct, required this.total, required this.passed, required this.exam, required this.date});
  final CountryProfile profile;
  final int correct, total;
  final bool passed, exam;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final t = TxText.pick, name = AppSettingsService.instance.profileName, color = passed ? TxColors.green : TxColors.gold;
    return AspectRatio(
      aspectRatio: 1.52,
      child: Container(
        decoration: BoxDecoration(color: const Color(0xFF0C1524), borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white24, width: 1.4)),
        clipBehavior: Clip.antiAlias,
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            width: 380,
            height: 250,
            child: Stack(children: [
              Positioned.fill(child: CustomPaint(painter: _Lanes(color))),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [const TxLogo(size: 27), const Spacer(), Text(profile.flag, style: const TextStyle(fontSize: 26))]),
                  const Spacer(),
                  if (name.isNotEmpty) Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                  Text(
                    passed
                        ? (exam ? t('Denemeyi geçti', 'Geslaagd voor het proefexamen', 'Prüfungstest bestanden', 'Passed the mock test') : t('Testi geçti', 'Geslaagd voor de test', 'Test bestanden', 'Passed the quiz'))
                        : t('Çalışmaya devam ediyor', 'Blijft oefenen', 'Lernt weiter', 'Keeps practising'),
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: color),
                  ),
                  const SizedBox(height: 6),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('$correct', style: TextStyle(fontSize: 58, height: .95, fontWeight: FontWeight.w900, color: color)),
                    Padding(padding: const EdgeInsets.only(bottom: 5), child: Text(' / $total', style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: Color(0xFFB9C4D6)))),
                  ]),
                  const SizedBox(height: 8),
                  Text('${planDate(date)}  ${t('TeoriX deneme sonucu, resmî belge değildir', 'TeoriX-oefenresultaat, geen officieel document', 'TeoriX-Übungsergebnis, kein amtliches Dokument', 'TeoriX practice result, not an official document')}', maxLines: 1, style: const TextStyle(fontSize: 11, color: TxColors.muted)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Lanes extends CustomPainter {
  const _Lanes(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final road = Path()
      ..moveTo(size.width * .62, size.height)
      ..lineTo(size.width * .84, size.height * .30)
      ..lineTo(size.width * .90, size.height * .30)
      ..lineTo(size.width * 1.12, size.height)
      ..close();
    canvas.drawPath(road, Paint()..color = const Color(0xFF17233A));
    final p = Paint()..color = color.withValues(alpha: .75);
    for (final (a, b, w) in [(.36, .43, 1.4), (.49, .59, 2.6), (.67, .82, 4.6), (.92, 1.1, 7.6)]) {
      canvas.drawLine(Offset(size.width * .87, size.height * a), Offset(size.width * .87, size.height * b), p..strokeWidth = w);
    }
  }

  @override
  bool shouldRepaint(_Lanes old) => old.color != color;
}

/// Kartı resim olarak paylaşır; olmazsa kullanıcıya söylenir.
Future<void> shareResult(BuildContext context, GlobalKey key, String text) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final box = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await box.toImage(pixelRatio: 1080 / box.size.width);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final file = File('${(await getTemporaryDirectory()).path}/teorix_sonuc.png');
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    await Share.shareXFiles([XFile(file.path, mimeType: 'image/png')], text: text);
  } catch (e) {
    debugPrint('Paylaşılamadı: $e');
    messenger.showSnackBar(SnackBar(content: Text(TxText.pick('Sonuç paylaşılamadı. Tekrar dene.', 'Delen is mislukt. Probeer opnieuw.', 'Teilen fehlgeschlagen. Versuche es erneut.', 'Could not share the result. Try again.'))));
  }
}
