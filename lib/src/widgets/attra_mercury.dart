import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/attra_colors.dart';
import 'attra_motion.dart';

/// Mercurio: la firma visual de Attra. Dos gotas que se atraen y se funden.
///
/// - [MercuryPiece]: objetos ya renderizados (estados vacíos, planes, tutorial).
/// - [MercuryView]: metal vivo dibujado por `shaders/mercurio.frag`.
///
/// Todo movimiento de aquí TERMINA: cuenta algo (un match, un cambio de
/// pestaña) y se queda quieto. Con movimiento reducido se ve ya acabado.
abstract final class Mercury {
  static const int maxDrops = 6;
  static ui.FragmentProgram? _program;

  /// Se llama una vez al arrancar. Si el dispositivo no puede con el shader se
  /// dibujan las mismas formas con un degradado.
  static Future<void> load() async {
    if (_program != null) return;
    try {
      _program = await ui.FragmentProgram.fromAsset('shaders/mercurio.frag');
    } catch (error) {
      debugPrint('Mercurio sin shader: $error');
    }
  }
}

/// Reflejos del metal: luz, cuerpo y canto.
class MercuryTone {
  const MercuryTone(this.light, this.body, this.edge);

  final Color light;
  final Color body;
  final Color edge;

  static const MercuryTone pearl =
      MercuryTone(Color(0xFFFFF1EE), Color(0xFFB9B2C0), Color(0xFFD6BCCB));

  /// Champagne: lo que ya significa Attra y Plus en toda la app.
  static const MercuryTone champagne =
      MercuryTone(Color(0xFFFFEBC4), Color(0xFFC8A66A), Color(0xFFDDB184));

  /// Perla sobre oscuro; en el tema claro, un metal que contraste.
  static MercuryTone onSurface(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? pearl
          : MercuryTone(
              const Color(0xFF6E6877),
              context.colors.accent,
              const Color(0xFF9A5E80),
            );
}

/// Una gota, o una cápsula si se da [to].
class MercuryDrop {
  const MercuryDrop(this.at, this.radius, {this.to});

  final Offset at;
  final double radius;
  final Offset? to;
}

/// Metal líquido. [blend] es la distancia a la que dos gotas se buscan.
class MercuryView extends StatefulWidget {
  const MercuryView({
    super.key,
    required this.drops,
    this.time = 2,
    this.tone = MercuryTone.pearl,
    this.warp = 0,
    this.blend = 10,
    this.relief = 0.3,
    this.grain = 34,
    this.calm = 0,
    this.glow = 0.35,
  }) : assert(drops.length <= Mercury.maxDrops);

  final List<MercuryDrop> drops;
  final double time;
  final MercuryTone tone;
  final double warp;
  final double blend;
  final double relief;
  final double grain;

  /// Apaga el metal bajo un texto claro; en negativo lo aclara para tinta.
  final double calm;
  final double glow;

  @override
  State<MercuryView> createState() => _MercuryViewState();
}

class _MercuryViewState extends State<MercuryView> {
  // Uno por vista: compartido, la última en pintar pisaría los datos del resto.
  final ui.FragmentShader? _shader = Mercury._program?.fragmentShader();

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size.infinite,
              painter: _MercuryPainter(_shader, widget),
            ),
          ),
        ),
      );
}

class _MercuryPainter extends CustomPainter {
  _MercuryPainter(this.shader, this.view);

  final ui.FragmentShader? shader;
  final MercuryView view;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final ui.FragmentShader? s = shader;
    final MercuryTone tone = view.tone;
    if (s == null) {
      final Paint paint = Paint()
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[tone.light, tone.body, tone.light],
        ).createShader(Offset.zero & size);
      for (final MercuryDrop d in view.drops) {
        if (d.radius <= 0) continue;
        if (d.to == null) {
          canvas.drawCircle(d.at, d.radius, paint);
        } else {
          canvas.drawLine(d.at, d.to!, paint..strokeWidth = d.radius * 2);
        }
      }
      return;
    }
    int i = 0;
    void put(List<double> values) {
      for (final double v in values) {
        s.setFloat(i++, v);
      }
    }

    put(<double>[size.width, size.height, view.time]);
    put(<double>[view.warp, view.blend, view.relief, view.grain]);
    put(<double>[view.calm, view.glow, 0]);
    for (final Color c in <Color>[tone.light, tone.body, tone.edge]) {
      put(<double>[c.r, c.g, c.b]);
    }
    const MercuryDrop none = MercuryDrop(Offset.zero, 0);
    final List<MercuryDrop> drops = <MercuryDrop>[
      ...view.drops,
      for (int k = view.drops.length; k < Mercury.maxDrops; k++) none,
    ];
    for (final MercuryDrop d in drops) {
      final Offset to = d.to ?? d.at;
      put(<double>[d.at.dx, d.at.dy, to.dx, to.dy]);
    }
    for (final MercuryDrop d in drops) {
      put(<double>[-1, 0, 0, math.max(0, d.radius)]);
    }
    canvas.drawRect(Offset.zero & size, Paint()..shader = s);
  }

  @override
  bool shouldRepaint(_MercuryPainter old) =>
      old.view.time != view.time ||
      old.view.drops != view.drops ||
      old.view.tone != view.tone ||
      old.view.calm != view.calm;
}

/// Objetos de mercurio renderizados (ver `tool/render/mercurio.py`).
enum MercuryPiece {
  marca,
  atraccion,
  corazon,
  charla,
  plan,
  escudo,
  rayo,
  estrella,
  moneda,
  plus,
  gema,
  lupa,
  campana;

  String get asset => 'assets/mercurio/$name.webp';
}

/// Una pieza de mercurio, siempre decorativa: el texto de al lado ya lo dice.
class MercuryImage extends StatelessWidget {
  const MercuryImage(this.piece, {super.key, this.size = 160});

  final MercuryPiece piece;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Image.asset(
          piece.asset,
          width: size,
          height: size,
          cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
              .round()
              .clamp(1, 640),
          filterQuality: FilterQuality.medium,
        ),
      );
}

/// Entrada de una pieza: llega flotando y se posa. Una sola vez.
class MercuryArrival extends StatelessWidget {
  const MercuryArrival({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween<double>(
            begin: AttraMotion.enabledOf(context) ? 0 : 1, end: 1),
        duration: const Duration(milliseconds: 620),
        curve: AttraMotion.enter,
        child: child,
        builder: (BuildContext context, double t, Widget? child) => Opacity(
          opacity: t.clamp(0, 1),
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - t)),
            child: Transform.scale(scale: 0.88 + 0.12 * t, child: child),
          ),
        ),
      );
}

/// Superficie de metal para la acción principal: perla con tinta encima.
class MercuryCapsule extends StatelessWidget {
  const MercuryCapsule({
    super.key,
    required this.child,
    this.tone = MercuryTone.pearl,
  });

  final Widget child;
  final MercuryTone tone;

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.passthrough,
        children: <Widget>[
          Positioned.fill(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints box) {
                // El pelo de margen deja que el canto se dibuje entero.
                final double r = box.maxHeight / 2 - 0.6;
                final double y = box.maxHeight / 2;
                return MercuryView(
                  drops: <MercuryDrop>[
                    MercuryDrop(Offset(r + 0.6, y), r,
                        to: Offset(
                            math.max(r + 0.6, box.maxWidth - r - 0.6), y)),
                  ],
                  tone: tone,
                  blend: 1,
                  relief: 0.5,
                  grain: 44,
                  calm: -0.74,
                  glow: 0,
                );
              },
            ),
          ),
          child,
        ],
      );
}

/// Gota que viaja a la pestaña elegida: se estira al salir y se recoge al
/// llegar, como si la pestaña la atrajera.
class MercuryIndicator extends StatefulWidget {
  const MercuryIndicator({
    super.key,
    required this.index,
    required this.count,
    this.size = const Size(26, 5),
  });

  final int index;
  final int count;

  /// Ancho y grosor de la gota en reposo.
  final Size size;

  @override
  State<MercuryIndicator> createState() => _MercuryIndicatorState();
}

class _MercuryIndicatorState extends State<MercuryIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: 1,
  );
  late int _from = widget.index;

  @override
  void didUpdateWidget(covariant MercuryIndicator old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    _from = old.index;
    if (AttraMotion.enabledOf(context)) {
      _c.forward(from: 0);
    } else {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) => AnimatedBuilder(
          animation: _c,
          builder: (BuildContext context, _) {
            final double slot = box.maxWidth / widget.count;
            final double y = box.maxHeight / 2;
            double x(num i) => slot * (i + 0.5);
            double at(double t) =>
                ui.lerpDouble(x(_from), x(widget.index), t.clamp(0, 1))!;
            // La cabeza sale antes que la cola: entre medias, la gota se estira.
            final double head = at(Curves.easeOutCubic.transform(_c.value));
            final double tail = at(Curves.easeInOutCubic.transform(_c.value));
            final double r = widget.size.height / 2;
            final double half = widget.size.width / 2 - r;
            return MercuryView(
              time: 2 + _c.value,
              drops: <MercuryDrop>[
                MercuryDrop(Offset(math.min(head, tail) - half, y), r,
                    to: Offset(math.max(head, tail) + half, y)),
              ],
              tone: MercuryTone.onSurface(context),
              blend: 1,
              glow: 0,
            );
          },
        ),
      );
}
