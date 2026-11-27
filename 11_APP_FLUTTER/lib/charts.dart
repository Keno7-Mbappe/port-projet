// Graphiques dessinés à la main (aucune dépendance) : barres verticales simples ou groupées,
// barres horizontales classées, anneau de progression. Les barres « montent comme la marée ».
import 'dart:math';
import 'package:flutter/material.dart';
import 'sea.dart';

class Series {
  final String name;
  final List<double> values;
  final Color color;
  const Series(this.name, this.values, this.color);
}

Widget _grow(Widget Function(double) builder) => still
    ? builder(1)
    : TweenAnimationBuilder<double>(tween: Tween(begin: 0, end: 1), duration: const Duration(milliseconds: 900), curve: Curves.easeOutCubic, builder: (_, v, _) => builder(v));

/// Barres verticales : une ou deux séries, valeur écrite au-dessus de chaque barre.
class VBars extends StatelessWidget {
  final List<String> labels;
  final List<Series> series;
  final String Function(double) format;
  final double height;
  const VBars({super.key, required this.labels, required this.series, required this.format, this.height = 190});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(children: [
      SizedBox(
          height: height,
          width: double.infinity,
          child: _grow((v) => CustomPaint(painter: _VBarsPainter(labels, series, format, v, t.colorScheme.onSurface, t.dividerColor)))),
      if (series.length > 1)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(spacing: 14, children: [
            for (final s in series)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 10, height: 10, decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(3))),
                const SizedBox(width: 6),
                Text(s.name, style: t.textTheme.bodySmall),
              ]),
          ]),
        ),
    ]);
  }
}

class _VBarsPainter extends CustomPainter {
  final List<String> labels;
  final List<Series> series;
  final String Function(double) format;
  final double grow;
  final Color ink, grid;
  _VBarsPainter(this.labels, this.series, this.format, this.grow, this.ink, this.grid);

  void _text(Canvas c, String s, Offset center, double size, Color color, {bool bold = false}) {
    final tp = TextPainter(text: TextSpan(text: s, style: TextStyle(fontSize: size, color: color, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)), textDirection: TextDirection.ltr)
      ..layout();
    tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size s) {
    final maxV = max(1e-9, series.expand((e) => e.values).fold<double>(0, max));
    const top = 18.0, bottom = 22.0;
    final h = s.height - top - bottom, slot = s.width / labels.length;
    for (var g = 0; g <= 3; g++) {
      final y = top + h * g / 3;
      canvas.drawLine(Offset(0, y), Offset(s.width, y), Paint()..color = grid.withValues(alpha: 0.5));
    }
    final bw = min(46.0, slot * 0.7 / series.length);
    for (var i = 0; i < labels.length; i++) {
      final x0 = slot * i + (slot - bw * series.length) / 2;
      for (var k = 0; k < series.length; k++) {
        final v = series[k].values[i], bh = h * v / maxV * grow;
        final r = RRect.fromRectAndCorners(Rect.fromLTWH(x0 + bw * k + 1, top + h - bh, bw - 2, bh), topLeft: const Radius.circular(5), topRight: const Radius.circular(5));
        canvas.drawRRect(r, Paint()..color = series[k].color);
        if (slot >= 26 * series.length) _text(canvas, format(v), Offset(x0 + bw * k + bw / 2, top + h - bh - 8), 10, ink, bold: true);
      }
      _text(canvas, labels[i], Offset(slot * i + slot / 2, s.height - 9), 10.5, ink.withValues(alpha: 0.7));
    }
  }

  @override
  bool shouldRepaint(_VBarsPainter old) => old.grow != grow || old.series != series || old.ink != ink;
}

/// Barres horizontales classées, avec la valeur au bout.
class HBars extends StatelessWidget {
  final List<String> labels;
  final List<double> values;
  final List<String> notes;
  final Color color;
  final String Function(double) format;
  const HBars({super.key, required this.labels, required this.values, required this.notes, required this.color, required this.format});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), maxV = max(1e-9, values.fold<double>(0, max));
    return _grow((g) => Column(children: [
          for (var i = 0; i < labels.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                SizedBox(width: 64, child: Text(labels[i], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                Expanded(
                  child: LayoutBuilder(
                      builder: (_, c) => Stack(children: [
                            Container(height: 22, decoration: BoxDecoration(color: t.dividerColor.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(7))),
                            Container(
                                height: 22,
                                width: c.maxWidth * values[i] / maxV * g,
                                decoration: BoxDecoration(gradient: LinearGradient(colors: [color.withValues(alpha: 0.75), color]), borderRadius: BorderRadius.circular(7))),
                          ])),
                ),
                SizedBox(width: 50, child: Text(format(values[i]), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
                SizedBox(width: 62, child: Text(notes[i], textAlign: TextAlign.right, style: t.textTheme.bodySmall)),
              ]),
            ),
        ]));
  }
}

/// Anneau de progression (contrôles réussis).
class Ring extends StatelessWidget {
  final double ratio;
  final String label;
  final Color color;
  const Ring({super.key, required this.ratio, required this.label, required this.color});
  @override
  Widget build(BuildContext context) => SizedBox(
      width: 92,
      height: 92,
      child: _grow((g) => CustomPaint(
          painter: _RingPainter(ratio * g, color, Theme.of(context).dividerColor),
          child: Center(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))))));
}

class _RingPainter extends CustomPainter {
  final double ratio;
  final Color color, track;
  _RingPainter(this.ratio, this.color, this.track);
  @override
  void paint(Canvas canvas, Size s) {
    final r = Rect.fromCircle(center: s.center(Offset.zero), radius: s.width / 2 - 6);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, 2 * pi, false, p..color = track.withValues(alpha: 0.5));
    canvas.drawArc(r, -pi / 2, 2 * pi * ratio, false, p..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.ratio != ratio;
}
