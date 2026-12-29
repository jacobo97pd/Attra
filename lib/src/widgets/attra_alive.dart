import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import '../theme/app_colors.dart';
import '../theme/attra_colors.dart';
import 'attra_attraction.dart';
import 'attra_mercury.dart';
import 'attra_motion.dart';

/// El mercurio dentro de la app: las mismas dos gotas del acceso, contando lo
/// que está pasando en cada pantalla. Solo la espera real se mueve sin parar.

/// Espera pequeña (botones, filas): dos gotas que se persiguen y se tocan.
/// Ocupa lo que le dé su caja; suelto, [size].
class AttraSpinner extends StatefulWidget {
  const AttraSpinner({super.key, this.color, this.size = 36});

  final Color? color;
  final double size;

  @override
  State<AttraSpinner> createState() => _AttraSpinnerState();
}

class _AttraSpinnerState extends State<AttraSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100), value: 0.1);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AttraMotion.enabledOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: widget.size,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _SpinnerPainter(
              _c,
              widget.color ??
                  IconTheme.of(context).color ??
                  context.colors.accent,
            ),
          ),
        ),
      );
}

class _SpinnerPainter extends CustomPainter {
  _SpinnerPainter(this.turn, this.color) : super(repaint: turn);

  final Animation<double> turn;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.shortestSide;
    final double a = turn.value * 2 * math.pi;
    // Dos veces por vuelta se buscan, se tocan y se sueltan.
    final double near = (1 - math.cos(2 * a)) / 2;
    final double r = s * ui.lerpDouble(0.32, 0.22, near)!;
    final Offset dir = Offset(math.cos(a), math.sin(a));
    final Offset c = size.center(Offset.zero);
    final Paint paint = Paint()..color = color;
    canvas.drawCircle(c - dir * r, s * 0.19, paint);
    canvas.drawCircle(c + dir * r, s * 0.14, paint);
    if (near > 0.55) {
      canvas.drawLine(
          c - dir * r,
          c + dir * r,
          paint
            ..strokeWidth = s * 0.17 * (near - 0.55) / 0.45
            ..strokeCap = StrokeCap.butt);
    }
  }

  @override
  bool shouldRepaint(_SpinnerPainter old) => old.color != color;
}

/// Espera de una pantalla o sección entera.
class AttraWaiting extends StatelessWidget {
  const AttraWaiting({super.key, this.height = 88, this.tone});

  final double height;

  /// Por defecto, el que contrasta con el tema. Sobre fotos, perla.
  final MercuryTone? tone;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Cargando',
        child: AttraAttraction(
          scene: AttractionScene.approach,
          progress: 0.3,
          waiting: true,
          height: height,
          tone: tone ?? MercuryTone.onSurface(context),
        ),
      );
}

/// Señal del gesto sobre la tarjeta, pegada al dedo. [pull] va de -1 a 1:
/// hacia "me interesa" las dos gotas se funden; hacia "paso" se separan.
class AttraSwipeSign extends StatelessWidget {
  const AttraSwipeSign({super.key, required this.pull});

  final double pull;

  static const Size size = Size(124, 68);

  @override
  Widget build(BuildContext context) {
    final double t = pull.abs().clamp(0.0, 1.0);
    final bool like = pull > 0;
    if (t <= 0.01) return const SizedBox.shrink();
    final Offset c = size.center(Offset.zero);
    final Offset d =
        Offset(like ? ui.lerpDouble(36, 7, t)! : ui.lerpDouble(17, 43, t)!, 0);
    final double r =
        like ? ui.lerpDouble(13, 22, t)! : ui.lerpDouble(17, 10, t)!;
    return Semantics(
      label: like ? 'Me interesa' : 'Paso',
      child: Opacity(
        opacity: math.min(1, t * 2.4),
        child: Transform.scale(
          scale: 0.84 + 0.16 * t,
          child: Container(
            width: size.width,
            height: size.height,
            decoration: BoxDecoration(
              color: AppColors.black.withValues(alpha: 0.62),
              borderRadius: BorderRadius.circular(size.height / 2),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                Positioned.fill(
                  child: MercuryView(
                    drops: <MercuryDrop>[
                      MercuryDrop(c - d, r),
                      MercuryDrop(c + d, like ? r : r * 0.8),
                    ],
                    time: 2 + pull,
                    blend: 9,
                    grain: 18,
                    glow: 0,
                    calm: like ? -0.25 * t : 0,
                  ),
                ),
                Opacity(
                  opacity: ((t - 0.55) / 0.35).clamp(0.0, 1.0),
                  child: Icon(like ? Icons.check_rounded : Icons.close_rounded,
                      size: 30,
                      color: like ? AppColors.brandInk : Colors.white),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Barra de progreso: un hilo de mercurio que se estira hasta su valor.
class MercuryProgress extends StatelessWidget {
  const MercuryProgress({
    super.key,
    required this.value,
    this.height = 9,
    this.label,
  });

  final double value;
  final double height;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final double v = value.clamp(0.0, 1.0);
    return Semantics(
      label: label,
      value: '${(v * 100).round()} %',
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: context.colors.surfaceLine,
          borderRadius: BorderRadius.circular(height / 2),
        ),
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(
              begin: AttraMotion.enabledOf(context) ? 0 : v, end: v),
          duration: AttraMotion.durationOf(
              context, const Duration(milliseconds: 760)),
          curve: AttraMotion.enter,
          builder: (BuildContext context, double t, _) => LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) {
              final double r = height / 2;
              return MercuryView(
                time: 2 + t,
                tone: MercuryTone.onSurface(context),
                blend: 1,
                grain: 22,
                glow: 0,
                drops: <MercuryDrop>[
                  if (t > 0)
                    MercuryDrop(Offset(r, r), r,
                        to: Offset(math.max(r, (box.maxWidth - r) * t), r)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Avatar de la otra persona con una gota que se le va arrimando según
/// conversáis los dos. [bond] de 0 (ni un mensaje) a 1. Decorativo.
class AttraBond extends StatelessWidget {
  const AttraBond({super.key, required this.bond, required this.child});

  final double bond;

  /// Un avatar de 36 de diámetro.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const Offset c = Offset(21, 23);
    return SizedBox(
      width: 53,
      height: 44,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: bond.clamp(0.0, 1.0)),
        duration:
            AttraMotion.durationOf(context, const Duration(milliseconds: 700)),
        curve: Curves.easeOutBack,
        child: child,
        builder: (BuildContext context, double t, Widget? child) => Stack(
          children: <Widget>[
            Positioned.fill(
              child: MercuryView(
                time: 2 + t,
                tone: MercuryTone.onSurface(context),
                blend: 6,
                grain: 16,
                glow: 0,
                drops: <MercuryDrop>[
                  MercuryDrop(c, ui.lerpDouble(17, 20.5, t)!),
                  MercuryDrop(
                      c +
                          Offset.fromDirection(
                              -0.62, ui.lerpDouble(29, 20, t)!),
                      ui.lerpDouble(3.2, 6, t)!),
                ],
              ),
            ),
            Positioned(left: c.dx - 18, top: c.dy - 18, child: child!),
          ],
        ),
      ),
    );
  }
}

/// Tirar para refrescar: las dos gotas se juntan con el dedo y, mientras
/// llegan los datos, se persiguen.
class AttraRefresh extends StatefulWidget {
  const AttraRefresh({super.key, required this.onRefresh, required this.child});

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<AttraRefresh> createState() => _AttraRefreshState();
}

class _AttraRefreshState extends State<AttraRefresh> {
  double _pull = 0;
  bool _armed = false;
  bool _loading = false;

  // [RefreshIndicator] decide cuándo refrescar: hace falta tirar un sexto del
  // alto visible. Aquí solo se mide lo mismo para dibujarlo.
  bool _measure(ScrollNotification n) {
    if (n.depth != 0 || _loading) return false;
    final ScrollMetrics m = n.metrics;
    final double full = m.viewportDimension / 6;
    double px = _pull * full;
    if (n is OverscrollNotification && n.dragDetails != null) {
      px -= n.overscroll;
    } else if (n is ScrollUpdateNotification) {
      if (m.pixels < m.minScrollExtent) {
        px = n.dragDetails == null ? 0 : m.minScrollExtent - m.pixels;
      } else if (px > 0) {
        px -= n.scrollDelta ?? 0;
      }
    } else if (n is ScrollEndNotification) {
      px = 0;
    }
    final double p = full <= 0 ? 0 : (px / full).clamp(0.0, 1.0);
    if (p != _pull) setState(() => _pull = p);
    return false;
  }

  void _status(RefreshIndicatorStatus? s) {
    final bool armed = s == RefreshIndicatorStatus.armed;
    final bool loading =
        s == RefreshIndicatorStatus.snap || s == RefreshIndicatorStatus.refresh;
    if (armed && !_armed) HapticFeedback.selectionClick();
    setState(() {
      _armed = armed;
      _loading = loading;
      if (s == null || loading) _pull = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final double p = _armed || _loading ? 1 : _pull;
    const Size size = Size(76, 44);
    final Offset c = size.center(Offset.zero);
    // Recogido queda por encima del borde: sin recortar taparía la cabecera.
    return ClipRect(
      child: Stack(
        children: <Widget>[
          NotificationListener<ScrollNotification>(
            onNotification: _measure,
            child: RefreshIndicator.noSpinner(
              onRefresh: widget.onRefresh,
              onStatusChange: _status,
              child: widget.child,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: AnimatedSlide(
                // Sigue al dedo; solo al soltar se anima.
                duration: _pull > 0
                    ? Duration.zero
                    : AttraMotion.durationOf(
                        context, const Duration(milliseconds: 220)),
                curve: AttraMotion.enter,
                offset: Offset(0, -1.1 + 1.3 * p),
                child: Center(
                  child: Container(
                    key: const ValueKey<String>('attra-refresh'),
                    width: size.width,
                    height: size.height,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: context.colors.surfaceHigh,
                      borderRadius: BorderRadius.circular(size.height / 2),
                    ),
                    child: _loading
                        ? AttraSpinner(size: 30, color: context.colors.accent)
                        : MercuryView(
                            time: 2 + p,
                            tone: MercuryTone.onSurface(context),
                            blend: 6,
                            grain: 14,
                            glow: 0,
                            drops: <MercuryDrop>[
                              MercuryDrop(
                                  c - Offset(ui.lerpDouble(22, 7, p)!, 0), 10),
                              MercuryDrop(
                                  c + Offset(ui.lerpDouble(22, 7, p)!, 0),
                                  ui.lerpDouble(5, 10, p)!),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
