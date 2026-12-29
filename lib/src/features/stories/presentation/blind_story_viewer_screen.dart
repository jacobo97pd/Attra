import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../theme/app_colors.dart';
import '../../feed/domain/rewind_policy.dart';
import '../domain/story.dart';
import '../domain/story_composer.dart';
import 'blind_wall_controller.dart';
import '../../../widgets/attra_alive.dart';
import '../../../widgets/attra_mercury.dart';

/// Visor A CIEGAS a pantalla completa: Discover por dentro.
///
/// Solo se muestran NOMBRE y EDAD. Nada de estudios, trabajo, bio, intereses,
/// prompts ni verificaciones: eso se desbloquea con el match. La idea del
/// producto es conocer a la persona por lo que cuenta, no por su ficha.
///
/// Navegación: toque a la derecha avanza, a la izquierda retrocede y, al pasar
/// la última historia, se salta a la SIGUIENTE PERSONA. Deslizar da like o pasa,
/// y el botón central manda un Super Attra. Ninguna de esas acciones se resuelve
/// aquí: todas vuelven al feed por [BlindWallController] para que compartan gate
/// de likes, contadores, métricas, rewind y anuncios.
///
/// La barra de acciones lleva además la MARCHA ATRÁS, porque es aquí donde se
/// dan los likes y los pases. El estado (bloqueada, disponible, sin nada que
/// deshacer) lo calcula el feed en [RewindState]: el visor solo lo pinta. Ese
/// botón no rompe el "a ciegas": habla del plan de quien mira, no de la persona
/// que se está viendo.
///
/// No hay música ni pista de audio propia: lo único que suena es el audio del
/// vídeo que ha grabado esa persona.
class BlindStoryViewerScreen extends StatefulWidget {
  const BlindStoryViewerScreen({super.key, required this.controller});

  final BlindWallController controller;

  @override
  State<BlindStoryViewerScreen> createState() => _BlindStoryViewerScreenState();
}

class _BlindStoryViewerScreenState extends State<BlindStoryViewerScreen>
    with SingleTickerProviderStateMixin {
  /// Desplazamiento a partir del cual el gesto cuenta como like/pase.
  static const double _swipeThreshold = 90;

  /// Cuánto dura una historia de imagen cuando el autor no fijó duración.
  static const int _defaultImageSeconds = 5;

  /// Cuánto se enseña el aviso de "medio roto" antes de seguir con las demás.
  static const Duration _mediaErrorHold = Duration(seconds: 3);

  /// Margen sobre la duración del vídeo antes de pasar de historia por nuestra
  /// cuenta (el evento de fin puede llegar tarde, o no llegar nunca).
  static const Duration _videoWatchdogSlack = Duration(seconds: 3);

  BlindWallPerson? _person;
  int _storyIndex = 0;

  VideoPlayerController? _video;
  Timer? _imageTimer;

  /// Reloj de seguridad del medio actual.
  ///
  /// La imagen tiene su `Timer.periodic`; el vídeo dependía EN EXCLUSIVA de que
  /// el reproductor avisara del final. Si no inicializaba (catch de `_load`) o
  /// si el MP4 llegaba sin duración fiable, `_onVideoTick` no disparaba nunca
  /// `_next()`: tres historias vivas y solo se veía la primera, con las otras
  /// dos alcanzables únicamente si el usuario adivinaba que hay que tocar el
  /// lado derecho de la pantalla.
  Timer? _mediaWatchdog;

  Duration _imageElapsed = Duration.zero;
  Duration _imageDuration = const Duration(seconds: _defaultImageSeconds);
  DateTime? _lastImageTick;
  String? _mediaError;
  bool _paused = false;

  /// Acción en vuelo (like/pase/Attra): bloquea la entrada hasta que el feed
  /// responde, para no enviar dos likes con un doble gesto.
  bool _busy = false;

  /// Acción YA decidida pero todavía animándose (los 240 ms del deslizamiento).
  ///
  /// `_busy` solo se levanta cuando termina la animación, así que durante ese
  /// cuarto de segundo los botones seguían activos: tocar "Paso" y acto seguido
  /// "Me gusta" cancelaba la primera animación, disparaba su acción, avanzaba de
  /// persona y el like acababa cayendo sobre la SIGUIENTE, a la que el usuario
  /// no había visto nada.
  bool _actionPending = false;

  /// Entrada bloqueada: ya hay una acción decidida (animándose o en vuelo).
  bool get _locked => _busy || _actionPending;

  late final AnimationController _swipeAnim;
  Animation<double>? _swipeTween;

  /// Identifica la animación de deslizamiento en curso. `reset()` CANCELA la
  /// anterior y su `whenCompleteOrCancel` se dispara igual: sin este contador,
  /// una animación abortada ejecutaba su acción sobre otra persona.
  int _swipeSeq = 0;
  double _dx = 0;
  double _screenWidth = 360;

  /// Story que se está reproduciendo ahora mismo. El índice no vale como ancla:
  /// la lista de la persona cambia sola cuando una de sus historias caduca.
  String? _currentStoryId;

  Story? get _story {
    final List<Story> stories = _person?.stories ?? const <Story>[];
    if (stories.isEmpty) return null;
    // Clamp: una historia puede caducar mientras se está viendo y el grupo se
    // encoge por debajo del índice actual.
    return stories[_storyIndex.clamp(0, stories.length - 1)];
  }

  @override
  void initState() {
    super.initState();
    _swipeAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    )..addListener(() {
        final Animation<double>? tween = _swipeTween;
        if (tween != null) setState(() => _dx = tween.value);
      });
    _person = widget.controller.current;
    widget.controller.addListener(_onWallChanged);
    // El aviso de "vista" tiene que salir del frame de construcción: marca
    // vistas hace setState en el feed y eso revienta si se llama durante build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onWallChanged);
    _swipeAnim.dispose();
    _imageTimer?.cancel();
    _mediaWatchdog?.cancel();
    _video?.dispose();
    super.dispose();
  }

  /// Cierra ESTE visor.
  ///
  /// Con algo encima (el diálogo de match, el sheet del límite de pendientes,
  /// el menú de seguridad) un `pop` se llevaría por delante la pantalla
  /// equivocada, así que en ese caso se saca esta ruta de la pila sin tocar el
  /// resto.
  void _closeSelf() {
    if (!mounted) return;
    final NavigatorState navigator = Navigator.of(context);
    final ModalRoute<Object?>? route = ModalRoute.of(context);
    if (route == null || route.isCurrent) {
      navigator.maybePop();
      return;
    }
    navigator.removeRoute(route);
  }

  /// El feed manda: cuando cambia la persona actual (like, pase, rewind, una
  /// historia caducada o un bloqueo), el visor se resincroniza.
  void _onWallChanged() {
    if (!mounted) return;
    if (widget.controller.shouldClose) {
      _closeSelf();
      return;
    }
    final BlindWallPerson? next = widget.controller.current;
    if (next == null) {
      _closeSelf();
      return;
    }
    final bool samePerson = next.uid == _person?.uid;
    // Reanclaje por storyId: a la MISMA persona se le puede caducar una historia
    // mientras se la estás viendo. Con el índice a pelo, la lista se encogía por
    // debajo, `_storyIndex` pasaba a señalar otra historia mientras seguía
    // sonando la anterior, la barra de segmentos mentía y al acabar el vídeo se
    // saltaba a la siguiente persona sin haber enseñado la última.
    final int anchored = samePerson
        ? next.stories.indexWhere((Story s) => s.storyId == _currentStoryId)
        : -1;
    setState(() {
      _person = next;
      if (!samePerson) {
        _storyIndex = 0;
      } else if (anchored >= 0) {
        _storyIndex = anchored;
      } else if (_storyIndex >= next.stories.length) {
        _storyIndex = next.stories.isEmpty ? 0 : next.stories.length - 1;
      }
    });
    // Se recarga si cambia la persona o si la historia que sonaba ya no está. Si
    // sigue estando (el caso normal: el stream emite hasta cuando alguien, en
    // cualquier parte, ve una historia ajena) NO se toca el reproductor.
    // Con una acción decidida NO se arranca nada: el diálogo de match y el
    // revelado del perfil se abren después, y si no, la siguiente persona se
    // ponía a sonar por detrás de la celebración. Lo arranca [_act] al terminar.
    if (anchored < 0 && !_locked) _load();
  }

  Future<void> _load() async {
    _imageTimer?.cancel();
    _mediaWatchdog?.cancel();
    // Invariante: quien deja de ser `_video` queda DESECHADO aquí mismo. Por eso
    // la carga que llegue tarde no vuelve a desecharlo (sería un doble dispose,
    // que en debug revienta al llamar dos veces a `super.dispose()`), solo se
    // retira.
    _video?.dispose();
    _video = null;
    if (!mounted) return;
    setState(() {
      _mediaError = null;
      _paused = false;
      _imageElapsed = Duration.zero;
      _lastImageTick = null;
    });
    final Story? story = _story;
    _currentStoryId = story?.storyId;
    if (story == null) return;
    widget.controller.onStoriesSeen(<Story>[story]);

    if (story.isImage) {
      if (story.imageUrl.isEmpty) {
        _failMedia('Esta historia no tiene imagen.');
        return;
      }
      _imageDuration = Duration(
        seconds: story.durationSeconds > 0
            ? story.durationSeconds
            : _defaultImageSeconds,
      );
      _lastImageTick = DateTime.now();
      _imageTimer = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => _onImageTick(),
      );
      setState(() {});
      return;
    }
    if (story.videoUrl.isEmpty) {
      _failMedia('Esta historia no tiene vídeo.');
      return;
    }
    final VideoPlayerController controller =
        VideoPlayerController.networkUrl(Uri.parse(story.videoUrl));
    _video = controller;
    try {
      await controller.initialize().timeout(const Duration(seconds: 20));
      // Mientras se inicializaba puede haberse pasado de historia o de persona:
      // sin esta comprobación el vídeo viejo se ponía a sonar encima del nuevo.
      if (!mounted || !identical(_video, controller)) return;
      controller
        ..addListener(_onVideoTick)
        ..setVolume(1);
      if (!_paused) {
        controller.play();
        _armVideoWatchdog(controller, story);
      }
      setState(() {});
    } catch (_) {
      if (mounted && identical(_video, controller)) {
        _failMedia('No se pudo reproducir el vídeo.');
      }
    }
  }

  /// Marca la historia como no reproducible y SIGUE con las demás.
  ///
  /// Antes esto solo pintaba el aviso y salía: ni temporizador ni listener, así
  /// que nada volvía a llamar a `_next()` y una historia rota se quedaba con el
  /// relato entero de esa persona.
  void _failMedia(String message) {
    if (!mounted) return;
    setState(() => _mediaError = message);
    _mediaWatchdog?.cancel();
    if (_paused) return;
    _mediaWatchdog = Timer(_mediaErrorHold, () {
      if (mounted) _next();
    });
  }

  /// Reloj de seguridad del vídeo: si el reproductor no avisa del final, se pasa
  /// igualmente. `_onVideoTick` exige `duration > 0` y `position >= duration`, y
  /// un MP4 sin átomo de duración (o un evento `completed` que no llega) no
  /// cumple ninguna de las dos aunque el vídeo se vea perfecto.
  void _armVideoWatchdog(VideoPlayerController controller, Story story) {
    final Duration reported = controller.value.duration;
    final Duration base = reported > Duration.zero
        ? reported
        : Duration(
            seconds: story.durationSeconds > 0
                ? story.durationSeconds
                : kStoryMaxVideoDuration.inSeconds,
          );
    _mediaWatchdog?.cancel();
    _mediaWatchdog = Timer(base + _videoWatchdogSlack, () {
      if (mounted && identical(_video, controller)) _next();
    });
  }

  void _onVideoTick() {
    final VideoPlayerController? controller = _video;
    if (controller == null || !mounted) return;
    final VideoPlayerValue value = controller.value;
    if (value.isInitialized &&
        !value.isPlaying &&
        !_paused &&
        value.duration > Duration.zero &&
        value.position >= value.duration) {
      _next();
    } else {
      setState(() {});
    }
  }

  void _onImageTick() {
    if (!mounted) return;
    final Story? story = _story;
    if (story == null || !story.isImage) return;
    final DateTime now = DateTime.now();
    final DateTime? last = _lastImageTick;
    if (last != null && !_paused) _imageElapsed += now.difference(last);
    _lastImageTick = now;
    if (_imageElapsed >= _imageDuration) {
      _next();
    } else {
      setState(() {});
    }
  }

  void _next() {
    if (_locked) return;
    final BlindWallPerson? person = _person;
    if (person == null) return;
    if (_storyIndex < person.stories.length - 1) {
      setState(() => _storyIndex += 1);
      _load();
      return;
    }
    // Se acabaron sus historias: siguiente PERSONA. Mirar no es opinar, así que
    // no se manda ni like ni pase; el feed sí cuenta la impresión.
    _imageTimer?.cancel();
    _mediaWatchdog?.cancel();
    _video?.pause();
    widget.controller.onSkip();
  }

  /// Retrocede DENTRO de la persona. No vuelve a la persona anterior a
  /// propósito: a esa ya se le mandó un like o un pase, y "des-verla" no
  /// desharía la acción. Para eso está el botón de marcha atrás de la barra,
  /// que sí deshace el gesto (con su gate de plan).
  void _prev() {
    if (_locked) return;
    if (_storyIndex == 0) {
      // En la primera historia el toque izquierdo la reinicia, que es lo que
      // espera quien se ha perdido algo.
      _load();
      return;
    }
    setState(() => _storyIndex -= 1);
    _load();
  }

  void _pause() {
    // El reloj de seguridad se para con el dedo encima: si siguiera corriendo,
    // mantener pulsado para leer un texto acabaría saltando de historia.
    _mediaWatchdog?.cancel();
    _video?.pause();
    setState(() => _paused = true);
  }

  void _resume() {
    setState(() => _paused = false);
    if (_mediaError != null) {
      _failMedia(_mediaError!);
      return;
    }
    _lastImageTick = DateTime.now();
    final VideoPlayerController? controller = _video;
    if (controller != null && controller.value.isInitialized) {
      // Se rearma con lo que QUEDA de vídeo, no con su duración entera.
      final Duration left =
          controller.value.duration - controller.value.position;
      _mediaWatchdog?.cancel();
      _mediaWatchdog = Timer(
        (left > Duration.zero ? left : Duration.zero) + _videoWatchdogSlack,
        () {
          if (mounted && identical(_video, controller)) _next();
        },
      );
    }
    controller?.play();
    setState(() => _paused = false);
  }

  void _runTo(double target, {VoidCallback? onDone}) {
    final int seq = ++_swipeSeq;
    _swipeTween = Tween<double>(begin: _dx, end: target).animate(
      CurvedAnimation(parent: _swipeAnim, curve: Curves.easeOut),
    );
    _swipeAnim
      ..reset()
      ..forward().whenCompleteOrCancel(() {
        // Solo la ÚLTIMA animación lanzada ejecuta su acción: `reset()` cancela
        // la anterior y dispara su callback igualmente, y esa acción iba a caer
        // sobre la persona equivocada.
        if (seq != _swipeSeq || !mounted) return;
        onDone?.call();
      });
  }

  /// Ejecuta una acción del feed y libera la entrada pase lo que pase. Si la
  /// acción avanza de persona, [_onWallChanged] ya habrá reseteado el gesto.
  Future<void> _act(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    _imageTimer?.cancel();
    _mediaWatchdog?.cancel();
    _video?.pause();
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _actionPending = false;
          _dx = 0;
        });
        // Arranca lo que toque: la historia de la persona siguiente si la acción
        // avanzó, o la misma si no llegó a hacerlo (sin Attras, límite de
        // pendientes, error de red). Sin esto se quedaba congelada con el
        // temporizador ya cancelado.
        _load();
      }
    }
  }

  Future<void> _like() async {
    if (_locked) return;
    // La entrada se bloquea AQUÍ, no en `_act`: entre el gate y el final de la
    // animación hay casi medio segundo en el que se podía decidir otra cosa.
    setState(() => _actionPending = true);
    // Mismo gate que la tarjeta del feed (límite de conversaciones pendientes).
    //
    // Si el gate LANZA hay que soltar la entrada igualmente: `_actionPending` se
    // levanta antes de esperarlo y solo lo bajaban el "no permitido" y `_act`,
    // así que una excepción del gate (registra analítica y abre un bottom sheet)
    // dejaba `_locked` puesto para siempre: `_next` y `_prev` pasaban a no hacer
    // nada y el visor se quedaba clavado en la historia que hubiera, con las
    // demás inalcanzables.
    bool allowed;
    try {
      allowed = await widget.controller.beforeLike();
    } catch (_) {
      if (!mounted) return;
      setState(() => _actionPending = false);
      _runTo(0);
      return;
    }
    if (!mounted) return;
    if (!allowed) {
      setState(() => _actionPending = false);
      _runTo(0);
      return;
    }
    _runTo(_screenWidth * 1.2,
        onDone: () => unawaited(_act(widget.controller.onLike)));
  }

  void _pass() {
    if (_locked) return;
    setState(() => _actionPending = true);
    _runTo(-_screenWidth * 1.2,
        onDone: () => unawaited(_act(widget.controller.onPass)));
  }

  void _superAttra() {
    if (_locked) return;
    unawaited(_act(widget.controller.onSuperAttra));
  }

  /// Marcha atrás DESDE el visor: aquí es donde se dan los likes y los pases, así
  /// que aquí tiene que estar el botón de deshacerlos.
  ///
  /// Va por `_act` como el resto: pausa el medio, bloquea la entrada y, cuando el
  /// feed contesta, recarga lo que toque (la persona recuperada si se deshizo, o
  /// la misma si el plan no lo permitía). Sin eso, el visor se quedaba con el
  /// temporizador cancelado y la historia congelada.
  void _rewind() {
    if (_locked) return;
    // Bloqueada (Free) o sin munición, el feed solo enseña un aviso —y abre el
    // paywall—: no hay ni llamada de red ni cambio de persona. Pasarlo por
    // `_act` recargaba la historia desde el segundo 0 CADA vez que se tocaba el
    // gancho, por debajo del paywall, así que el usuario perdía el vídeo que
    // estaba viendo justo al pulsar el botón que la app quiere que pulse.
    if (widget.controller.rewind.status != RewindStatus.ready) {
      unawaited(widget.controller.onRewind());
      return;
    }
    unawaited(_act(widget.controller.onRewind));
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_locked) return;
    setState(() => _dx += details.delta.dx);
  }

  void _onDragEnd(DragEndDetails details) {
    if (_locked) return;
    if (_dx.abs() <= _swipeThreshold) {
      _runTo(0);
      return;
    }
    if (_dx > 0) {
      unawaited(_like());
    } else {
      _pass();
    }
  }

  double get _progress {
    final Story? story = _story;
    if (story == null) return 0;
    if (story.isImage) {
      if (_imageDuration <= Duration.zero) return 0;
      return (_imageElapsed.inMilliseconds / _imageDuration.inMilliseconds)
          .clamp(0.0, 1.0);
    }
    final VideoPlayerController? controller = _video;
    if (controller == null ||
        !controller.value.isInitialized ||
        controller.value.duration <= Duration.zero) {
      return 0;
    }
    return (controller.value.position.inMilliseconds /
            controller.value.duration.inMilliseconds)
        .clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final BlindWallPerson? person = _person;
    _screenWidth = MediaQuery.of(context).size.width;
    final double visualDx = MediaQuery.disableAnimationsOf(context) ? 0 : _dx;
    return Scaffold(
      backgroundColor: Colors.black,
      body: person == null
          ? const Center(child: AttraWaiting(tone: MercuryTone.pearl))
          : GestureDetector(
              onHorizontalDragUpdate: _onDragUpdate,
              onHorizontalDragEnd: _onDragEnd,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  Transform.translate(
                    offset: Offset(visualDx, 0),
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        Positioned.fill(child: _mediaLayer()),
                        const _Scrim(top: true),
                        const _Scrim(top: false),
                        if (_story?.visualOverlays.isNotEmpty ?? false)
                          _overlaysLayer(),
                      ],
                    ),
                  ),
                  SafeArea(
                    child: Column(
                      children: <Widget>[
                        const SizedBox(height: 6),
                        _segments(person),
                        _header(person),
                        const Spacer(),
                        _actionBar(),
                      ],
                    ),
                  ),
                  if (_paused)
                    const IgnorePointer(
                      child: Center(
                        child: Icon(Icons.play_arrow_rounded,
                            color: Colors.white70, size: 72),
                      ),
                    ),
                  IgnorePointer(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 120),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          _SwipeStamp(
                            progress:
                                (-visualDx / _swipeThreshold).clamp(0.0, 1.0),
                            icon: Icons.close_rounded,
                            label: 'Paso',
                          ),
                          _SwipeStamp(
                            progress:
                                (visualDx / _swipeThreshold).clamp(0.0, 1.0),
                            icon: Icons.favorite_rounded,
                            label: 'Me gusta',
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _mediaLayer() {
    final Story? story = _story;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // Zona izquierda = atrás, resto = adelante (patrón universal de stories).
      onTapUp: (TapUpDetails details) {
        if (details.localPosition.dx < _screenWidth * 0.32) {
          _prev();
        } else {
          _next();
        }
      },
      onLongPressStart: (_) => _pause(),
      onLongPressEnd: (_) => _resume(),
      child: _mediaError != null || story == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(Icons.hide_image_outlined,
                        color: Colors.white70, size: 48),
                    const SizedBox(height: 12),
                    Text(
                      _mediaError ?? 'Esta historia ya no está disponible.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            )
          : story.isImage
              ? CachedNetworkImage(
                  imageUrl: story.imageUrl,
                  fit: BoxFit.cover,
                  placeholder: (BuildContext context, String url) =>
                      const Center(
                          child: AttraWaiting(tone: MercuryTone.pearl)),
                  errorWidget:
                      (BuildContext context, String url, Object error) =>
                          const Center(
                    child: Icon(Icons.broken_image_outlined,
                        color: Colors.white70, size: 48),
                  ),
                )
              : _videoLayer(),
    );
  }

  Widget _videoLayer() {
    final VideoPlayerController? controller = _video;
    if (controller == null || !controller.value.isInitialized) {
      return const Center(child: AttraWaiting(tone: MercuryTone.pearl));
    }
    return FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: controller.value.size.width,
        height: controller.value.size.height,
        child: VideoPlayer(controller),
      ),
    );
  }

  Widget _segments(BlindWallPerson person) {
    final double progress = _progress;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < person.stories.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    value: i < _storyIndex
                        ? 1.0
                        : i == _storyIndex
                            ? progress
                            : 0.0,
                    backgroundColor: Colors.white.withValues(alpha: 0.28),
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Cabecera del visor. Aquí SOLO va nombre y edad: cualquier dato extra
  /// (ciudad, trabajo, verificación…) rompe el "a ciegas".
  Widget _header(BlindWallPerson person) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 0),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  person.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                    shadows: <Shadow>[
                      Shadow(blurRadius: 8, color: Colors.black87),
                    ],
                  ),
                ),
                Text(
                  'Su perfil se desbloquea con el match',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.75),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (widget.controller.onSafety != null)
            IconButton(
              key: const ValueKey<String>('blind-viewer-safety'),
              tooltip: 'Reportar o bloquear',
              icon: const Icon(Icons.more_vert, color: Colors.white),
              onPressed: () async {
                final Story? target = _story;
                if (target == null || _locked) return;
                _pause();
                await widget.controller.onSafety!(target);
                if (mounted) _resume();
              },
            ),
          IconButton(
            tooltip: 'Cerrar',
            icon: const Icon(Icons.close_rounded, color: Colors.white),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }

  Widget _overlaysLayer() {
    final Story? story = _story;
    if (story == null) return const SizedBox.shrink();
    final Size size = MediaQuery.of(context).size;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          for (final StoryOverlay overlay in story.visualOverlays)
            _BlindOverlayView(overlay: overlay, canvasSize: size),
        ],
      ),
    );
  }

  Widget _actionBar() {
    final RewindState rewind = widget.controller.rewind;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
      // Cada botón en su columna elástica: con tres cabían holgados, con cuatro
      // (y las etiquetas, que son más anchas que los círculos) la fila se salía
      // 49 px en una pantalla de 320 y pintaba la franja de desbordamiento
      // encima del vídeo de otra persona.
      child: Row(
        children: <Widget>[
          // La marcha atrás va la PRIMERA, fuera del trío like/pase/Attra: no es
          // una opinión sobre esta persona, es corregir la anterior.
          //
          // Bloqueada (Free) NO se apaga: se ve en dorado, como el Super Attra,
          // porque es el gancho. Apagada de verdad solo cuando no queda nada que
          // deshacer, y aun así responde al toque para decirlo.
          Expanded(
            child: _ActionButton(
              key: const ValueKey<String>('blind-viewer-rewind'),
              icon: Icons.replay_rounded,
              label: rewind.label,
              semanticsLabel: '${rewind.label}. ${rewind.hint}',
              tooltip: rewind.hint,
              color: rewind.status == RewindStatus.locked
                  ? AppColors.gold
                  : Colors.white,
              dimmed: rewind.status == RewindStatus.empty,
              badge: rewind.counterLabel,
              small: true,
              onTap: _locked ? null : _rewind,
            ),
          ),
          Expanded(
            child: _ActionButton(
              key: const ValueKey<String>('blind-viewer-pass'),
              icon: Icons.close_rounded,
              label: 'Paso',
              color: Colors.white,
              onTap: _locked ? null : _pass,
            ),
          ),
          Expanded(
            child: _ActionButton(
              key: const ValueKey<String>('blind-viewer-attra'),
              icon: Icons.star_rounded,
              label: 'Super Attra',
              color: AppColors.gold,
              big: true,
              onTap: _locked ? null : _superAttra,
            ),
          ),
          Expanded(
            child: _ActionButton(
              key: const ValueKey<String>('blind-viewer-like'),
              icon: Icons.favorite_rounded,
              label: 'Me gusta',
              color: Colors.white,
              onTap: _locked ? null : () => unawaited(_like()),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sello de like/pase que aparece según se arrastra.
class _SwipeStamp extends StatelessWidget {
  const _SwipeStamp({
    required this.progress,
    required this.icon,
    required this.label,
  });

  final double progress;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    if (progress <= 0.02) return const SizedBox(width: 96);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Opacity(
        opacity: progress,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, color: Colors.white, size: 18),
              const SizedBox(width: 6),
              Text(label,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.big = false,
    this.small = false,
    this.dimmed = false,
    this.badge,
    this.semanticsLabel,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool big;

  /// Acción secundaria (la marcha atrás): más pequeña, para que no compita con
  /// like/pase/Attra, que son la decisión de verdad.
  final bool small;

  /// Se ve pero está sin munición. Distinto de `onTap == null`: sigue
  /// respondiendo al toque para poder EXPLICAR por qué no hace nada, en vez de
  /// quedarse mudo.
  final bool dimmed;

  /// Contador pequeño sobre el icono (cuántos gestos quedan por deshacer).
  final String? badge;
  final String? semanticsLabel;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final double size = big
        ? 68
        : small
            ? 48
            : 56;
    final Color iconColor = (onTap == null || dimmed) ? Colors.white38 : color;
    final Widget button = Semantics(
      button: true,
      enabled: onTap != null,
      label: semanticsLabel ?? label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Material(
                color: Colors.white.withValues(alpha: 0.14),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTap,
                  child: SizedBox(
                    width: size,
                    height: size,
                    child: Icon(icon,
                        color: iconColor,
                        size: big
                            ? 34
                            : small
                                ? 24
                                : 28),
                  ),
                ),
              ),
              if (badge != null)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badge!,
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: dimmed ? 0.5 : 0.8),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
    final String? message = tooltip;
    if (message == null) return button;
    return Tooltip(message: message, child: button);
  }
}

class _Scrim extends StatelessWidget {
  const _Scrim({required this.top});
  final bool top;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Align(
        alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
        child: Container(
          height: top ? 170 : 260,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: top ? Alignment.topCenter : Alignment.bottomCenter,
              end: top ? Alignment.bottomCenter : Alignment.topCenter,
              colors: <Color>[
                Colors.black.withValues(alpha: 0.6),
                Colors.transparent,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Texto/sticker superpuesto de la historia, en su posición normalizada.
class _BlindOverlayView extends StatelessWidget {
  const _BlindOverlayView({required this.overlay, required this.canvasSize});

  final StoryOverlay overlay;
  final Size canvasSize;

  @override
  Widget build(BuildContext context) {
    final bool sticker = overlay.type == StoryOverlayType.sticker;
    final double width = sticker ? 120 : 240;
    final double height = sticker ? 90 : 92;
    return Positioned(
      left: overlay.x * canvasSize.width - width / 2,
      top: overlay.y * canvasSize.height - height / 2,
      width: width,
      height: height,
      child: Transform.rotate(
        angle: overlay.rotation,
        child: Transform.scale(
          scale: overlay.scale,
          child: sticker
              ? Center(
                  child:
                      Text(overlay.text, style: const TextStyle(fontSize: 48)))
              : Container(
                  alignment: Alignment.center,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: overlay.background
                        ? Colors.black.withValues(alpha: 0.55)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    overlay.text,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    textAlign: switch (overlay.align) {
                      StoryOverlayAlign.left => TextAlign.left,
                      StoryOverlayAlign.center => TextAlign.center,
                      StoryOverlayAlign.right => TextAlign.right,
                    },
                    style: TextStyle(
                      color: Color(overlay.colorValue),
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      height: 1.08,
                      shadows: const <Shadow>[
                        Shadow(blurRadius: 8, color: Colors.black87),
                        Shadow(blurRadius: 2, color: Colors.black),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
