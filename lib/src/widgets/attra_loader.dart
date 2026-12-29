import 'package:flutter/material.dart';

import '../theme/attra_colors.dart';
import 'attra_alive.dart';
import 'attra_attraction.dart';

/// Loader de marca: la Λ de Attra con sus gotas dando vueltas.
/// Sustituye a los spinners genericos en procesos con espera real.
///
/// Uso suelto:
/// ```dart
/// const AttraLogoLoader(size: 64, label: 'Subiendo video...')
/// ```
///
/// Uso como overlay durante una tarea async:
/// ```dart
/// await runWithAttraLoader(
///   context,
///   () => repo.uploadVideo(...),
///   message: 'Subiendo video...',
/// );
/// ```
class AttraLogoLoader extends StatelessWidget {
  const AttraLogoLoader({super.key, this.size = 72, this.label});

  /// Lado del logo en su tamano base.
  final double size;

  /// Texto opcional bajo el logo, por ejemplo "Subiendo foto...".
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
        label: label ?? 'Cargando',
        liveRegion: true,
        child: ExcludeSemantics(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AttraAttraction(
                scene: AttractionScene.brand,
                waiting: true,
                formsOnEntry: true,
                height: size * 1.7,
              ),
              if (label != null) ...<Widget>[
                const SizedBox(height: 18),
                Text(
                  label!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    // El overlay siempre va sobre un fondo oscuro difuminado:
                    // texto blanco de alto contraste.
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
}

/// Capa a pantalla completa: oscurece el fondo.
/// Bloquea la interaccion mientras dura la tarea.
class AttraLoadingOverlay extends StatelessWidget {
  const AttraLoadingOverlay({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    // Va en el Overlay raíz: sin Material, el texto saldría subrayado.
    return Material(
        type: MaterialType.transparency,
        child: AbsorbPointer(
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: ColoredBox(color: Colors.black.withValues(alpha: 0.72)),
              ),
              Center(child: AttraLogoLoader(size: 76, label: message)),
            ],
          ),
        ));
  }
}

/// Franja de carga compacta y NO bloqueante.
///
/// Para tareas en curso que no deben tapar la pantalla: por ejemplo, enviar
/// una foto en el chat mientras se puede seguir escribiendo o mandando otra
/// cosa. Antes esto era un `LinearProgressIndicator` suelto, la única subida
/// de la app que no llevaba la marca: un hilo gris sin nombre ni logo, frente
/// al logo vivo del resto de subidas. Mismo lenguaje visual que
/// [AttraLogoLoader] (gotas que se persiguen) a escala de banner.
class AttraInlineLoader extends StatelessWidget {
  const AttraInlineLoader({super.key, required this.label});

  /// Qué se está enviando, por ejemplo "Enviando foto…".
  final String label;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: label,
      liveRegion: true,
      child: ExcludeSemantics(
        child: ColoredBox(
          color: isDark
              ? Colors.black.withValues(alpha: 0.28)
              : context.colors.surfaceHigh,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AttraSpinner(size: 18, color: context.colors.accent),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: isDark ? Colors.white : context.colors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ejecuta [task] mostrando el overlay de marca encima de todo y lo retira al
/// terminar, tambien si lanza. Devuelve el resultado de la tarea.
///
/// No requiere tocar el estado de la pantalla: envuelve la llamada async.
Future<T> runWithAttraLoader<T>(
  BuildContext context,
  Future<T> Function() task, {
  String? message,
}) async {
  final OverlayState overlay = Overlay.of(context, rootOverlay: true);
  final OverlayEntry entry = OverlayEntry(
    builder: (BuildContext _) => AttraLoadingOverlay(message: message),
  );
  overlay.insert(entry);
  try {
    return await task();
  } finally {
    entry.remove();
  }
}
