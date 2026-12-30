import 'package:flutter/material.dart';

import '../../../theme/attra_colors.dart';

/// Tarjeta de "fuerza del perfil": muestra el score de completitud y anima a
/// completar (gratis). No penaliza por campos sensibles (los calcula el
/// ProfileCompletionCalculator, que no los pondera).
class ProfileStrengthCard extends StatelessWidget {
  const ProfileStrengthCard({
    super.key,
    required this.percent,
    required this.onEdit,
    this.pendingTasks = const <String>[],
  });

  final int percent;
  final VoidCallback onEdit;

  /// Todas las tareas pendientes, con el mismo criterio de completitud.
  final List<String> pendingTasks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final value = percent.clamp(0, 100);
    final done = value == 100;
    final ring = Semantics(
        container: true,
        label: 'Completitud del perfil',
        value: '$value',
        excludeSemantics: true,
        child: SizedBox.square(
            dimension: 64,
            child: Stack(alignment: Alignment.center, children: [
              Positioned.fill(
                  child: CircularProgressIndicator(
                      value: value / 100,
                      strokeWidth: 6,
                      strokeCap: StrokeCap.round,
                      backgroundColor:
                          colors.textSecondary.withValues(alpha: .22),
                      color: colors.accent)),
              Padding(
                  padding: const EdgeInsets.all(6),
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('$value%',
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800)))),
            ])));
    final details =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(done ? 'Perfil completo al 100%' : 'Completar perfil',
          style: theme.textTheme.titleLarge
              ?.copyWith(fontSize: 19, fontWeight: FontWeight.w800)),
      if (!done && pendingTasks.isEmpty)
        const Text('No tienes tareas pendientes.'),
      for (final task in pendingTasks)
        Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(task,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: colors.textSecondary))),
    ]);
    return Material(
      color: colors.surfaceHigh,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: colors.textSecondary.withValues(alpha: .16))),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
          onTap: onEdit,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: LayoutBuilder(builder: (context, box) {
              final compact = box.maxWidth < 252 ||
                  MediaQuery.textScalerOf(context).scale(16) > 23;
              final icon = Icon(
                  done
                      ? Icons.check_circle_outline
                      : Icons.chevron_right_rounded,
                  color: colors.accent);
              return compact
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                          Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [ring, icon]),
                          const SizedBox(height: 14),
                          details
                        ])
                  : Row(children: [
                      ring,
                      const SizedBox(width: 18),
                      Expanded(child: details),
                      icon
                    ]);
            }),
          )),
    );
  }
}
