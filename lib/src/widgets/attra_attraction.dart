import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'attra_mercury.dart';

/// Lo que la pieza está contando.
enum AttractionScene {
  /// La Λ de Attra, con sus gotas alrededor.
  brand,

  /// Dos gotas que se acercan: cuanto más completo, más juntas.
  approach,

  /// Seis gotas en corro, una por cifra. Al completarse se funden en una.
  gather,
}

/// La protagonista de los flujos de Attra: UN solo metal que no desaparece al
/// cambiar de paso, sino que se transforma. Su forma sale de lo que la persona
/// lleva hecho ([progress]), de si hay que esperar ([waiting]) y de los fallos
/// ([failures]); el texto solo lo acompaña.
///
/// El reloj se para en cuanto llega a su forma. Con movimiento reducido salta
/// directamente a ella.
class AttraAttraction extends StatefulWidget {
  const AttraAttraction({
    super.key,
    required this.scene,
    this.progress = 0,
    this.waiting = false,
    this.failures = 0,
    this.height = 160,
    this.tone = MercuryTone.pearl,
    this.formsOnEntry = false,
  });

  final AttractionScene scene;

  /// De 0 a 1.
  final double progress;

  /// Mientras se espera al servidor, las gotas sueltas dan vueltas.
  final bool waiting;

  /// Al subir, las gotas se repelen un instante y vuelven.
  final int failures;
  final double height;
  final MercuryTone tone;

  /// Entra como una sola gota y se abre hasta la forma de [scene].
  final bool formsOnEntry;

  @override
  State<AttraAttraction> createState() => _AttraAttractionState();
}

class _AttraAttractionState extends State<AttraAttraction>
    with SingleTickerProviderStateMixin {
  static const double _morphSeconds = 0.62;
  static const double _kickSeconds = 0.46;

  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  bool _still = false;

  late List<MercuryDrop> _from = widget.formsOnEntry ? _single : _pose();
  double _morph = 1;
  double _kick = 0;
  double _angle = 0;
  double _clock = 2;

  @override
  void initState() {
    super.initState();
    if (widget.formsOnEntry) _morph = 0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    _wake();
  }

  @override
  void didUpdateWidget(covariant AttraAttraction old) {
    super.didUpdateWidget(old);
    if (old.scene != widget.scene ||
        old.progress != widget.progress ||
        old.waiting != widget.waiting) {
      // Sale de donde esté, también a mitad de otro cambio: nunca da un salto.
      _from = _current(of: old);
      _angle = 0;
      _morph = 0;
    }
    if (widget.failures > old.failures) _kick = 1;
    _wake();
  }

  void _wake() {
    if (_still) {
      _ticker.stop();
      _morph = 1;
      _kick = 0;
      _angle = 0;
    } else if (!_ticker.isActive && (_morph < 1 || _kick > 0 || _waits)) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  bool get _waits => widget.waiting;

  void _tick(Duration elapsed) {
    final double dt =
        ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05).toDouble();
    _last = elapsed;
    setState(() {
      _clock += dt;
      _morph = math.min(1, _morph + dt / _morphSeconds);
      _kick = math.max(0, _kick - dt / _kickSeconds);
      if (_waits) _angle += dt * 2.6;
    });
    if (_morph >= 1 && _kick <= 0 && !_waits) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  // ── Formas, en unidades de una caja de 150 de alto centrada en 0,0 ─────────

  static final List<MercuryDrop> _single = <MercuryDrop>[
    const MercuryDrop(Offset.zero, 30),
    for (int i = 0; i < 5; i++) const MercuryDrop(Offset.zero, 8),
  ];

  static Offset _turn(double x, double y, double a) => Offset(
      x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a));

  List<MercuryDrop> _pose({AttraAttraction? of}) {
    final AttraAttraction w = of ?? widget;
    final double p = w.progress.clamp(0, 1).toDouble();
    switch (w.scene) {
      case AttractionScene.brand:
        // Con progreso, las gotas sueltas se arriman a la letra.
        final double k = 1 - 0.24 * p;
        return <MercuryDrop>[
          const MercuryDrop(Offset(-1, -50), 11, to: Offset(-37, 47)),
          const MercuryDrop(Offset(1, -50), 11, to: Offset(37, 47)),
          MercuryDrop(_turn(57 * k, -14 * k, _angle), 7),
          MercuryDrop(_turn(-54 * k, 14 * k, _angle), 4.5),
          MercuryDrop(_turn(46 * k, -42 * k, _angle), 2.6),
          const MercuryDrop(Offset(0, -50), 1),
        ];
      case AttractionScene.approach:
        final double d = ui.lerpDouble(50, 25, p)!;
        return <MercuryDrop>[
          MercuryDrop(Offset(-d, 0), 31),
          MercuryDrop(_turn(d + 5, 0, _angle), ui.lerpDouble(17, 25, p)!),
          for (int i = 0; i < 4; i++) MercuryDrop(Offset(-d, 0), 2),
        ];
      case AttractionScene.gather:
        final int done = (p * 6).round();
        if (done == 6) {
          // Una sola gota; mientras se comprueba, otra pequeña le da la vuelta.
          return <MercuryDrop>[
            const MercuryDrop(Offset.zero, 34),
            MercuryDrop(w.waiting ? _turn(0, -47, _angle) : Offset.zero, 10),
            for (int i = 0; i < 4; i++) const MercuryDrop(Offset.zero, 6),
          ];
        }
        return <MercuryDrop>[
          for (int i = 0; i < 6; i++)
            MercuryDrop(
              _turn(0, -46, _angle + i * math.pi / 3),
              i < done ? 16 : 5.5,
            ),
        ];
    }
  }

  List<MercuryDrop> _current({AttraAttraction? of}) {
    final List<MercuryDrop> to = _pose(of: of);
    final double t = Curves.easeOutBack.transform(_morph);
    // Empujón: hacia fuera y de vuelta.
    final double push = 1 + 0.42 * math.sin(_kick * math.pi) * _kick;
    return <MercuryDrop>[
      for (int i = 0; i < 6; i++)
        MercuryDrop(
          Offset.lerp(_from[i].at, to[i].at, t)! * push,
          math.max(0, ui.lerpDouble(_from[i].radius, to[i].radius, t)!),
          to: Offset.lerp(
                  _from[i].to ?? _from[i].at, to[i].to ?? to[i].at, t)! *
              push,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final double s = widget.height / 150;
    final Size size = Size(widget.height * 1.3, widget.height);
    final Offset c = size.center(Offset.zero);
    return SizedBox.fromSize(
      size: size,
      child: MercuryView(
        time: _clock,
        tone: widget.tone,
        blend: math.max(1, 7 * s),
        grain: math.max(9, 34 * s),
        glow: 0,
        drops: <MercuryDrop>[
          for (final MercuryDrop d in _current())
            MercuryDrop(c + d.at * s, d.radius * s, to: c + d.to! * s),
        ],
      ),
    );
  }
}
