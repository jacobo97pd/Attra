import 'package:flutter/material.dart';

import '../../../widgets/attra_buttons.dart';
import '../../../widgets/attra_mercury.dart';
import '../../../widgets/attra_motion.dart';
import '../../../theme/attra_colors.dart';

class _TutorialPage {
  const _TutorialPage({
    required this.piece,
    required this.title,
    required this.body,
  });

  final MercuryPiece piece;
  final String title;
  final String body;
}

const List<_TutorialPage> _pages = <_TutorialPage>[
  _TutorialPage(
    piece: MercuryPiece.marca,
    title: 'Bienvenido a Attra',
    body:
        'Conoce personas con intención, rompe el hielo con naturalidad y lleva '
        'la conexión a la vida real cuando te apetezca.',
  ),
  _TutorialPage(
    piece: MercuryPiece.atraccion,
    title: 'Descubre a tu manera',
    body:
        'Explora perfiles compatibles, revisa quién te ha dado like y elige si '
        'buscas citas, amistad o ambas. Puedes cambiarlo cuando quieras.',
  ),
  _TutorialPage(
    piece: MercuryPiece.charla,
    title: 'Conecta de verdad',
    body: 'Un like puede abrir una conversación. Los prompts, el audio y '
        '«Proponer un plan» te ayudan a pasar del match a algo que apetezca de '
        'verdad.',
  ),
  _TutorialPage(
    piece: MercuryPiece.escudo,
    title: 'Tú tienes el control',
    body: 'Decide qué muestras, bloquea o reporta cuando lo necesites y usa '
        'SafeDate al quedar. Tu ubicación nunca se comparte automáticamente.',
  ),
];

/// Introducción breve a Attra. Se muestra tras el onboarding y se puede volver
/// a abrir desde Ajustes.
class TutorialScreen extends StatefulWidget {
  const TutorialScreen({super.key});

  static Future<void> show(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const TutorialScreen(),
      ),
    );
  }

  @override
  State<TutorialScreen> createState() => _TutorialScreenState();
}

class _TutorialScreenState extends State<TutorialScreen> {
  final PageController _controller = PageController();
  int _index = 0;

  bool get _isLast => _index == _pages.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_isLast) {
      _finish();
      return;
    }
    if (!AttraMotion.enabledOf(context)) {
      _controller.jumpToPage(_index + 1);
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _finish() {
    final NavigatorState navigator = Navigator.of(context);
    if (navigator.canPop()) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: TextButton(
                  onPressed: _finish,
                  child: const Text('Saltar tutorial'),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (int index) => setState(() => _index = index),
                itemBuilder: (BuildContext context, int index) =>
                    _TutorialPageView(
                  page: _pages[index],
                  position: index + 1,
                  total: _pages.length,
                ),
              ),
            ),
            Semantics(
              label: 'Página ${_index + 1} de ${_pages.length}',
              container: true,
              excludeSemantics: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  for (int i = 0; i < _pages.length; i++)
                    AnimatedContainer(
                      duration: AttraMotion.durationOf(
                          context, const Duration(milliseconds: 220)),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == _index ? 22 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: i == _index
                            ? context.colors.accent
                            : context.colors.surfaceLine,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
              child: AttraPrimaryButton(
                label: _isLast ? 'Entrar en Attra' : 'Continuar',
                onPressed: _next,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TutorialPageView extends StatelessWidget {
  const _TutorialPageView({
    required this.page,
    required this.position,
    required this.total,
  });

  final _TutorialPage page;
  final int position;
  final int total;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 8, 28, 24),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  'Paso $position de $total',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: context.colors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                MercuryArrival(
                  child: MercuryImage(
                    page.piece,
                    size: (constraints.maxHeight * 0.42).clamp(120, 260),
                  ),
                ),
                const SizedBox(height: 28),
                Semantics(
                  header: true,
                  child: Text(
                    page.title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  page.body,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: context.colors.textSecondary,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
