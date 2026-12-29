import 'package:flutter/material.dart';
import '../core/app_localizations.dart';
import '../core/theme.dart';

class TxCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  const TxCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.color});
  @override
  Widget build(BuildContext context) => Material(
        color: color ?? TxColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: Colors.white.withValues(alpha: .055))),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      );
}

/// Uygulamanın kendi logosu; [size] görünür harf yüksekliğine yakındır.
class TxLogo extends StatelessWidget {
  final double size;
  const TxLogo({super.key, this.size = 30});
  @override
  Widget build(BuildContext context) => Image.asset('assets/brand/logo.webp', height: size * 1.45, semanticLabel: 'TeoriX', filterQuality: FilterQuality.medium);
}

/// Boş ya da hatalı ekran: ne olduğu ve ne yapılacağı.
class TxEmpty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? body;
  final String? action;
  final VoidCallback? onAction;
  const TxEmpty({super.key, required this.icon, required this.title, this.body, this.action, this.onAction});
  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 52, color: TxColors.muted),
            const SizedBox(height: 16),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, height: 1.25, fontWeight: FontWeight.w900)),
            if (body != null) ...[
              const SizedBox(height: 8),
              Text(body!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.45, color: TxColors.muted)),
            ],
            if (action != null) ...[
              const SizedBox(height: 20),
              FilledButton(onPressed: onAction, child: Text(action!)),
            ],
          ]),
        ),
      );
}

/// Seçilebilen büyük satır.
class TxChoice extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;
  const TxChoice({super.key, required this.title, this.subtitle, this.icon, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: selected ? const Color(0xFF2B141B) : TxColors.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: selected ? TxColors.red : Colors.white12, width: selected ? 1.8 : 1)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                child: Row(children: [
                  if (icon != null) ...[Icon(icon, color: selected ? TxColors.red : TxColors.muted), const SizedBox(width: 14)],
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                      if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text(subtitle!, style: const TextStyle(fontSize: 14, height: 1.3, color: TxColors.muted))),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Icon(selected ? Icons.check_circle_rounded : Icons.circle_outlined, color: selected ? TxColors.red : Colors.white24),
                ]),
              ),
            ),
          ),
        ),
      );
}

class RingProgress extends StatelessWidget {
  final double value;
  final String center;
  final String caption;
  final double size;
  const RingProgress({super.key, required this.value, required this.center, required this.caption, this.size = 116});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          SizedBox(width: size, height: size, child: CircularProgressIndicator(value: value.clamp(0.0, 1.0).toDouble(), strokeWidth: 10, backgroundColor: Colors.white10, color: TxColors.green)),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Text(center, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
            Text(caption, style: const TextStyle(fontSize: 12, color: TxColors.muted)),
          ])
        ]),
      );
}

/// Sıfırdan sonuca sayan halka.
class CountRing extends StatelessWidget {
  final int value;
  const CountRing({super.key, required this.value});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 1300),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => SizedBox(
          width: 104,
          height: 104,
          child: Stack(fit: StackFit.expand, children: [
            CircularProgressIndicator(value: v / 100, strokeWidth: 10, strokeCap: StrokeCap.round, backgroundColor: Colors.white10, color: value >= 70 ? TxColors.green : TxColors.gold),
            Center(child: Text(TxText.pick('%${v.round()}', '${v.round()}%', '${v.round()} %', '${v.round()}%'), style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w900))),
          ]),
        ),
      );
}

/// Cevap verilince ekranın kenarından geçen yeşil ya da kırmızı ışık.
class AnswerLight extends StatelessWidget {
  final bool correct, on;
  const AnswerLight({super.key, required this.correct, required this.on});
  @override
  Widget build(BuildContext context) => !on || MediaQuery.disableAnimationsOf(context)
      ? const SizedBox.shrink()
      : IgnorePointer(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 1, end: 0),
            duration: const Duration(milliseconds: 750),
            curve: Curves.easeOut,
            builder: (_, v, __) => v == 0
                ? const SizedBox.shrink()
                : DecoratedBox(decoration: BoxDecoration(border: Border.all(width: 3 + 7 * v, color: (correct ? TxColors.green : TxColors.red).withValues(alpha: .85 * v)))),
          ),
        );
}
