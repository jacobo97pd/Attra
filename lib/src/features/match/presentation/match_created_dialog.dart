import 'package:flutter/material.dart';

import '../../../theme/attra_colors.dart';
import '../../../widgets/attra_buttons.dart';
import '../../../widgets/attra_image.dart';
import '../../../widgets/attra_mercury.dart';
import '../../../widgets/attra_motion.dart';
import '../../spark/data/spark_service.dart';
import '../../spark/presentation/spark_game_screen.dart';
import '../domain/like.dart';

/// Todo lo necesario para ofrecer Attra Spark desde la pantalla de match sin que
/// quien la abre tenga que repetir el flujo (invitar + abrir la sala).
///
/// Qué fallaba: la misma pantalla de match ofrecía "jugar 5 minutos" cuando
/// venías de Likes recibidos (que sí implementaba el flujo) y no lo ofrecía
/// cuando venías del feed, así que el juego aparecía o desaparecía según por
/// dónde hubieras hecho match.
class MatchSparkOffer {
  const MatchSparkOffer({
    required this.service,
    required this.matchId,
    required this.currentUid,
    required this.otherUid,
    required this.otherName,
    this.onOpenChat,
  });

  final SparkService service;

  /// Id del match/chat (Spark usa el mismo id determinista).
  final String matchId;
  final String currentUid;
  final String otherUid;
  final String otherName;

  /// Abre el chat normal al terminar o salir de la partida.
  final VoidCallback? onOpenChat;

  bool get isUsable =>
      matchId.isNotEmpty && currentUid.isNotEmpty && otherUid.isNotEmpty;
}

/// Pantalla "¡Es un match!" de Attra: dos fotos con canto de mercurio que se
/// acercan hasta fundirse, intereses en común y CTAs (enviar mensaje / seguir
/// viendo). Backward compatible: mantiene `showMatchCreatedDialog`.
Future<void> showMatchCreatedDialog(
  BuildContext context, {
  required String name,
  required String? photoUrl,
  required bool hasAttra,
  String? currentUserPhotoUrl,
  List<String> sharedInterests = const <String>[],
  String? originComment,
  String? originPhotoUrl,
  LikeTargetType? originType,
  VoidCallback? onOpenChat,
  VoidCallback? onPlaySpark,
  MatchSparkOffer? sparkOffer,
  Future<void> Function(String text)? onSendFirstMessage,
}) {
  for (final String? url in <String?>[photoUrl, currentUserPhotoUrl]) {
    AttraImage.precache(context, url);
  }
  // Transición rápida tipo "pop" (fade + escala) en vez del slide lento.
  return Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: true,
    fullscreenDialog: true,
    transitionDuration: const Duration(milliseconds: 200),
    reverseTransitionDuration: const Duration(milliseconds: 140),
    pageBuilder: (_, __, ___) => _MatchCelebrationScreen(
      name: name,
      photoUrl: photoUrl,
      hasAttra: hasAttra,
      currentUserPhotoUrl: currentUserPhotoUrl,
      sharedInterests: sharedInterests,
      onOpenChat: onOpenChat,
      onPlaySpark: onPlaySpark,
      sparkOffer: sparkOffer,
    ),
    transitionsBuilder:
        (BuildContext context, Animation<double> animation, __, Widget child) {
      final Animation<double> curved =
          animation.drive(CurveTween(curve: Curves.easeOutCubic));
      final Widget content = FadeTransition(
        opacity: curved,
        child: MediaQuery.disableAnimationsOf(context)
            ? child
            : ScaleTransition(
                scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
                child: child,
              ),
      );
      return Stack(fit: StackFit.expand, children: <Widget>[
        // Establish the new plane promptly: discovery controls should not
        // remain legible through the people and message during the fade.
        FadeTransition(
          opacity: animation.drive(CurveTween(
              curve: const Interval(0, .25, curve: AttraMotion.enter))),
          child: ColoredBox(color: context.colors.bg),
        ),
        content,
      ]);
    },
  ));
}

class _MatchCelebrationScreen extends StatelessWidget {
  const _MatchCelebrationScreen({
    required this.name,
    required this.photoUrl,
    required this.hasAttra,
    this.currentUserPhotoUrl,
    this.sharedInterests = const <String>[],
    this.onOpenChat,
    this.onPlaySpark,
    this.sparkOffer,
  });

  final String name;
  final String? photoUrl;
  final bool hasAttra;
  final String? currentUserPhotoUrl;
  final List<String> sharedInterests;
  final VoidCallback? onOpenChat;
  final VoidCallback? onPlaySpark;
  final MatchSparkOffer? sparkOffer;

  void _close(BuildContext context) => Navigator.of(context).maybePop();

  /// Invita a Spark y abre la sala reemplazando esta pantalla (al salir del
  /// juego se vuelve a donde estabas, no a la celebración del match).
  Future<void> _startSpark(BuildContext context, MatchSparkOffer offer) async {
    final NavigatorState nav = Navigator.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final String sessionId = await offer.service.invite(
        matchId: offer.matchId,
        hostUid: offer.currentUid,
        guestUid: offer.otherUid,
      );
      if (!nav.mounted) return;
      await nav.pushReplacement(MaterialPageRoute<void>(
        builder: (_) => SparkGameScreen(
          service: offer.service,
          matchId: offer.matchId,
          sessionId: sessionId,
          currentUid: offer.currentUid,
          otherName: offer.otherName,
          onOpenChat: offer.onOpenChat,
        ),
      ));
    } on Exception {
      messenger.showSnackBar(
        const SnackBar(content: Text('No se pudo iniciar Attra Spark.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<String> interests = sharedInterests
        .map((String s) => s.trim())
        .where((String s) => s.isNotEmpty)
        .map(_capitalize)
        .toList(growable: false);
    final MatchSparkOffer? offer = sparkOffer;
    final VoidCallback? playSpark = onPlaySpark != null
        ? () {
            _close(context);
            onPlaySpark!();
          }
        : (offer != null && offer.isUsable)
            ? () => _startSpark(context, offer)
            : null;

    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: <Widget>[
              const Spacer(flex: 2),
              _MatchPhotos(
                currentUserPhotoUrl: currentUserPhotoUrl,
                matchedUserPhotoUrl: photoUrl,
                matchedName: name,
                hasAttra: hasAttra,
              ),
              const SizedBox(height: 24),
              Text('¡Es un match!',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.displayMedium),
              const SizedBox(height: 8),
              Text('$name y tú os gustáis',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: context.colors.textSecondary)),
              const SizedBox(height: 28),
              // Info rows.
              if (interests.isNotEmpty)
                _InfoRow(
                  icon: Icons.favorite_rounded,
                  title:
                      'Tenéis ${interests.length} ${interests.length == 1 ? "interés" : "intereses"} en común',
                  subtitle: _joinNatural(interests),
                ),
              if (interests.isNotEmpty) const SizedBox(height: 14),
              const _InfoRow(
                icon: Icons.chat_bubble_rounded,
                title: 'Ya podéis hablar',
                subtitle: 'Un saludo sencillo basta para empezar',
              ),
              const Spacer(flex: 3),
              // CTAs.
              AttraPrimaryButton(
                label: 'Enviar mensaje',
                icon: Icons.chat_bubble_rounded,
                onPressed: () {
                  _close(context);
                  onOpenChat?.call();
                },
              ),
              const SizedBox(height: 10),
              // Attra Spark: acepta el callback del llamante (Likes recibidos) o
              // resuelve el flujo aquí mismo con el servicio (feed), para que la
              // oferta sea idéntica vengas de donde vengas.
              if (playSpark != null) ...<Widget>[
                AttraSecondaryButton(
                  label: 'Jugar 5 min para romper el hielo',
                  onPressed: playSpark,
                ),
                const SizedBox(height: 10),
              ],
              AttraGhostButton(
                label: 'Seguir viendo',
                onPressed: () => _close(context),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  static String _capitalize(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  static String _joinNatural(List<String> items) {
    if (items.isEmpty) return '';
    if (items.length == 1) return items.first;
    return '${items.sublist(0, items.length - 1).join(', ')} y ${items.last}';
  }
}

/// Dos fotos rodeadas de mercurio: se acercan y el metal se funde en uno.
/// La entrada dura menos de un segundo y no retrasa ninguna acción.
class _MatchPhotos extends StatefulWidget {
  const _MatchPhotos({
    required this.currentUserPhotoUrl,
    required this.matchedUserPhotoUrl,
    required this.matchedName,
    required this.hasAttra,
  });

  final String? currentUserPhotoUrl;
  final String? matchedUserPhotoUrl;
  final String matchedName;
  final bool hasAttra;

  @override
  State<_MatchPhotos> createState() => _MatchPhotosState();
}

class _MatchPhotosState extends State<_MatchPhotos>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AttraMotion.enabledOf(context)) {
      _c.value = 1;
    } else if (_c.isDismissed) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const double ring = 11;
    const double pad = 18;
    // El brillo necesita aire alrededor para no cortarse en seco.
    const double bleed = 44;
    return LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
      final double width = constraints.maxWidth.clamp(0, 342).toDouble();
      // El cruce final entre las dos fotos, y el hueco extra al empezar.
      final double d = ((width - pad * 2) / 1.86).clamp(96, 168).toDouble();
      final double height = d + pad * 2;
      final Widget mine =
          _Bubble(url: widget.currentUserPhotoUrl, fallback: 'Tú', size: d);
      final Widget theirs = _Bubble(
        url: widget.matchedUserPhotoUrl,
        fallback: widget.matchedName.isNotEmpty
            ? widget.matchedName[0].toUpperCase()
            : '?',
        size: d,
      );
      return SizedBox(
        width: width,
        height: height,
        child: AnimatedBuilder(
          animation: _c,
          builder: (BuildContext context, _) {
            final double t = Curves.easeOutBack.transform(_c.value);
            final double half = d * (0.56 - 0.13 * t);
            final Offset center = Offset(width / 2, height / 2);
            final Offset left = center - Offset(half, 0);
            final Offset right = center + Offset(half, 0);
            Widget place(Offset at, Widget child) => Positioned(
                left: at.dx - d / 2, top: at.dy - d / 2, child: child);
            return Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Positioned(
                  left: -bleed,
                  right: -bleed,
                  top: -bleed,
                  bottom: -bleed,
                  child: MercuryView(
                    time: 2 + _c.value * 1.4,
                    tone: widget.hasAttra
                        ? MercuryTone.champagne
                        : MercuryTone.pearl,
                    drops: <MercuryDrop>[
                      MercuryDrop(
                          left + const Offset(bleed, bleed), d / 2 + ring),
                      MercuryDrop(
                          right + const Offset(bleed, bleed), d / 2 + ring),
                    ],
                    blend: 26,
                    glow: 0.16,
                  ),
                ),
                place(left, mine),
                place(right, theirs),
              ],
            );
          },
        ),
      );
    });
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(
      {required this.url, required this.fallback, required this.size});

  final String? url;
  final String fallback;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: ClipOval(
          child: AttraImage(url: url?.trim(), fallbackInitial: fallback),
        ),
      );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: context.colors.surfaceHigh,
          ),
          child: Icon(icon, color: context.colors.textPrimary, size: 20),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(title,
                  style: theme.textTheme.bodyLarge?.copyWith(
                      color: context.colors.textPrimary,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(subtitle,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: context.colors.textSecondary)),
            ],
          ),
        ),
      ],
    );
  }
}
