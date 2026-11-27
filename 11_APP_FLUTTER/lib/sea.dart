// L'identité visuelle de l'application, la même que celle du tableau de bord web :
// la photo du port en tête d'écran, le turquoise pour ce qui avance et l'orange pour ce qui attend, des transitions douces.
// (Le nom du fichier vient de l'ancienne version, qui dessinait une mer animée.)
import 'dart:math';
import 'package:flutter/material.dart';

const sea1 = Color(0xFF061726); // nuit de rade
const sea2 = Color(0xFF0A2135); // eau profonde
const sea3 = Color(0xFF0F9AA0); // turquoise : ce qui avance (visible sur fond clair comme sur fond sombre)
const tealBright = Color(0xFF35D3CF);
const orange = Color(0xFFE8702A); // orange balise : ce qui attend
const teal = Color(0xFF2A9D8F), sand = Color(0xFFF2C14E), sky = Color(0xFF4C9AFF);

/// Famille en largeur étendue (titres et grands chiffres) ; la famille normale est `Archivo`.
const wide = 'ArchivoWide';

/// `true` fige toutes les animations (captures d'écran, tests).
bool still = false;

/// Bandeau d'en-tête : la photo du terminal, un titre et une phrase. Le bas du bandeau se fond dans la page.
class SeaHeader extends StatefulWidget {
  final String title, subtitle;
  final double height;
  final Widget? trailing;
  const SeaHeader({super.key, required this.title, required this.subtitle, this.height = 190, this.trailing});
  @override
  State<SeaHeader> createState() => _SeaHeaderState();
}

class _SeaHeaderState extends State<SeaHeader> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  @override
  void initState() {
    super.initState();
    if (still) {
      c.value = 1;
    } else {
      c.forward();
    }
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return SizedBox(
      height: widget.height,
      child: Stack(fit: StackFit.expand, children: [
        ClipRect(
          child: AnimatedBuilder(
            animation: c,
            builder: (_, child) => Transform.scale(scale: 1 + 0.08 * (1 - Curves.easeOutCubic.transform(c.value)), child: child),
            child: Image.asset('assets/fond-port.jpg', fit: BoxFit.cover, alignment: const Alignment(0.15, -0.1)),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0, 0.5, 1], colors: [const Color(0xB0030D17), const Color(0x55030D17), bg]),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 14, 12, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: wide, color: Colors.white, fontSize: 27, fontWeight: FontWeight.w800, letterSpacing: -0.6, shadows: [Shadow(blurRadius: 18, color: Color(0x66000000))])),
                const SizedBox(height: 6),
                Text(widget.subtitle,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.92), fontSize: 13, height: 1.35, shadows: const [Shadow(blurRadius: 12, color: Color(0x80000000))])),
              ]),
            ),
            ?widget.trailing,
          ]),
        ),
      ]),
    );
  }
}

/// Transition douce entre deux écrans : fondu et léger glissement vers le haut.
Widget softTransition(Widget child, Animation<double> a) => FadeTransition(
    opacity: CurvedAnimation(parent: a, curve: Curves.easeOutCubic),
    child: SlideTransition(position: Tween(begin: const Offset(0, 0.025), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child));

/// Changement d'écran complet (connexion vers l'application).
class FadeRoute<T> extends PageRouteBuilder<T> {
  FadeRoute(Widget page)
      : super(
            pageBuilder: (_, _, _) => page,
            transitionDuration: Duration(milliseconds: still ? 0 : 450),
            transitionsBuilder: (_, a, _, child) => softTransition(child, a));
}

/// Fait émerger son enfant (fondu + léger glissement), avec un retard proportionnel à `index`.
class Reveal extends StatefulWidget {
  final int index;
  final Widget child;
  const Reveal({super.key, this.index = 0, required this.child});
  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> {
  bool shown = still;
  @override
  void initState() {
    super.initState();
    if (!still) {
      Future.delayed(Duration(milliseconds: 60 + 60 * min(widget.index, 8)), () {
        if (mounted) setState(() => shown = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedSlide(
      offset: shown ? Offset.zero : const Offset(0, 0.06),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(opacity: shown ? 1 : 0, duration: const Duration(milliseconds: 500), child: widget.child));
}

/// Chiffre qui monte jusqu'à sa valeur.
class CountUp extends StatelessWidget {
  final double value;
  final String Function(double) format;
  final TextStyle? style;
  const CountUp(this.value, this.format, {super.key, this.style});
  @override
  Widget build(BuildContext context) => still
      ? Text(format(value), style: style)
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value),
          duration: const Duration(milliseconds: 1100),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => Text(format(v), style: style));
}

/// Le logo : une pile de conteneurs.
class ContainerMark extends StatelessWidget {
  final double size;
  const ContainerMark({super.key, this.size = 34});
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _MarkPainter()));
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final k = s.width / 34;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(1 * k, 1 * k, 32 * k, 32 * k), Radius.circular(9 * k)), Paint()..color = const Color(0xFF071F33));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(1 * k, 1 * k, 32 * k, 32 * k), Radius.circular(9 * k)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = k
          ..color = const Color(0x2EFFFFFF));
    void box(double x, double y, Color c) => canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x * k, y * k, 6.4 * k, 5.4 * k), Radius.circular(k)), Paint()..color = c);
    const white = Color(0xFFE9F2F5);
    box(6, 21, tealBright);
    box(13.8, 21, const Color(0xFFFF8C52));
    box(21.6, 21, white);
    box(9.9, 14.8, const Color(0xFFFF8C52));
    box(17.7, 14.8, tealBright);
    box(13.8, 8.6, white);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => false;
}
