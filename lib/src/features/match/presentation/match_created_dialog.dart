import 'package:flutter/material.dart';

import '../../../theme/attra_colors.dart';
import '../../../widgets/attra_image.dart';
import '../../../widgets/attra_motion.dart';
import '../../../widgets/attra_violet.dart';

/// Celebración común a Descubrir y Likes. La acción abre una propuesta.
/// Nunca solicita permisos ni activa el micrófono o la cámara.
Future<void> showMatchCreatedDialog(
  BuildContext context, {
  required String name,
  required String? photoUrl,
  required bool hasAttra,
  String? currentUserPhotoUrl,
  List<String> sharedInterests = const <String>[],
  VoidCallback? onOpenChat,
}) {
  for (final url in [photoUrl, currentUserPhotoUrl]) {
    AttraImage.precache(context, url);
  }
  final interests = sharedInterests
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .map((s) => '${s[0].toUpperCase()}${s.substring(1)}')
      .toSet()
      .take(3);
  return Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: true,
    fullscreenDialog: true,
    transitionDuration: const Duration(milliseconds: 200),
    reverseTransitionDuration: const Duration(milliseconds: 140),
    pageBuilder: (page, _, __) => VioletMatch(
      name: name,
      me: currentUserPhotoUrl,
      them: photoUrl,
      reason: interests.isNotEmpty
          ? 'En común · ${interests.join(" · ")}'
          : hasAttra
              ? 'Habéis conectado con un Super Like'
              : '',
      close: () => Navigator.of(page).maybePop(),
      propose: onOpenChat == null
          ? null
          : () {
              if (ModalRoute.of(page)?.isCurrent != true) return;
              Navigator.of(page).pop();
              if (context.mounted) onOpenChat();
            },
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
