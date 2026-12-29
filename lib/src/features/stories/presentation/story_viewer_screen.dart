import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../theme/app_colors.dart';
import '../../match/data/match_service.dart';
import '../../safety/presentation/safety_actions.dart';
import '../data/story_service.dart';
import '../domain/story.dart';
import '../domain/story_composer.dart';
import '../../../widgets/attra_alive.dart';
import '../../../widgets/attra_mercury.dart';

/// Visor de stories a pantalla completa, estilo moderno (Instagram): vídeo a
/// pantalla completa con degradados, barra de progreso segmentada, cabecera con
/// autor y hora, mantener pulsado para pausar, y barra de respuesta con like,
/// Attra y texto. Registra la vista una vez; el like/Attra crea la interacción
/// (match si es recíproco) o va al chat si ya hay match.
class StoryViewerScreen extends StatefulWidget {
  const StoryViewerScreen({
    super.key,
    required this.stories,
    required this.initialIndex,
    required this.currentUid,
    required this.storyService,
    this.matchService,
  });

  final List<Story> stories;
  final int initialIndex;
  final String currentUid;
  final StoryService storyService;
  final MatchService? matchService;

  @override
  State<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends State<StoryViewerScreen> {
  final TextEditingController _reply = TextEditingController();
  final FocusNode _replyFocus = FocusNode();
  late int _index;
  VideoPlayerController? _controller;
  Timer? _imageTimer;

  /// Reloj de seguridad del medio actual.
  ///
  /// El vídeo es el ÚNICO medio sin reloj propio: la imagen avanza con
  /// `_imageTimer`, pero el vídeo dependía en exclusiva de que el reproductor
  /// avisara de que había terminado. Si no llegaba a inicializar (red mala,
  /// codec, URL caducada) o si el MP4 venía sin duración fiable, ese aviso no
  /// llegaba NUNCA: el visor se quedaba clavado en la primera historia y las
  /// demás solo se alcanzaban si el usuario adivinaba que hay que tocar la
  /// mitad derecha de la pantalla. Con tres historias y un vídeo el primero,
  /// eso es exactamente "he subido tres y solo veo el vídeo".
  Timer? _mediaWatchdog;

  Duration _imageElapsed = Duration.zero;
  Duration _imageDuration = const Duration(seconds: 5);
  DateTime? _lastImageTick;
  bool _sending = false;
  bool _paused = false;
  String? _mediaError;

  /// Cuánto se enseña el aviso de "medio roto" antes de seguir con las demás.
  static const Duration _mediaErrorHold = Duration(seconds: 3);

  /// Margen sobre la duración del vídeo antes de pasar de historia por nuestra
  /// cuenta (el evento de fin puede llegar unos ms tarde, o no llegar).
  static const Duration _videoWatchdogSlack = Duration(seconds: 3);

  /// storyId -> 'like' | 'attra' (reacción ya enviada esta sesión).
  final Map<String, String> _reactions = <String, String>{};

  Story get _story => widget.stories[_index];
  bool get _isMine => _story.ownerUid == widget.currentUid;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.stories.length - 1);
    _load();
  }

  @override
  void dispose() {
    _reply.dispose();
    _replyFocus.dispose();
    _imageTimer?.cancel();
    _mediaWatchdog?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _imageTimer?.cancel();
    _mediaWatchdog?.cancel();
    // Invariante: quien deja de ser `_controller` queda DESECHADO aquí mismo.
    // Por eso la carga que llegue tarde no vuelve a desecharlo (sería un doble
    // dispose), solo se retira.
    _controller?.dispose();
    _controller = null;
    setState(() {
      _mediaError = null;
      _paused = false;
      _imageElapsed = Duration.zero;
      _lastImageTick = null;
    });
    final Story s = _story;
    if (!_isMine) {
      widget.storyService.viewStory(s.storyId).catchError((_) {});
    }
    if (s.isImage) {
      if (s.imageUrl.isEmpty) {
        _failMedia('La story no tiene imagen.');
        return;
      }
      _imageDuration = Duration(
        seconds: s.durationSeconds > 0 ? s.durationSeconds : 5,
      );
      _lastImageTick = DateTime.now();
      _imageTimer = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => _onImageTick(),
      );
      setState(() {});
      return;
    }
    if (s.videoUrl.isEmpty) {
      _failMedia('La story no tiene video.');
      return;
    }
    final VideoPlayerController c =
        VideoPlayerController.networkUrl(Uri.parse(s.videoUrl));
    _controller = c;
    try {
      await c.initialize().timeout(const Duration(seconds: 20));
      // Mientras se inicializaba se puede haber pasado de historia: este
      // controlador ya no es el vigente (y `_load` ya lo desechó). Sin esta
      // comprobación el vídeo viejo se ponía a sonar por debajo de la foto
      // siguiente, y si fallaba escribía "No se pudo reproducir el video"
      // ENCIMA de una foto perfectamente válida: subes tres, se ve el vídeo y
      // las dos fotos salen como un error de vídeo.
      if (!mounted || !identical(_controller, c)) return;
      c
        ..addListener(_onTick)
        ..setVolume(1);
      if (!_paused) {
        c.play();
        _armVideoWatchdog(c, s);
      }
      setState(() {});
    } catch (_) {
      if (!mounted || !identical(_controller, c)) return;
      _failMedia('No se pudo reproducir el video.');
    }
  }

  /// Marca la historia como no reproducible y SIGUE con las demás.
  ///
  /// Antes esto solo pintaba el aviso: nada programaba el avance, así que un
  /// fallo pasajero de un medio se comía el resto del grupo.
  void _failMedia(String message) {
    if (!mounted) return;
    setState(() => _mediaError = message);
    _mediaWatchdog?.cancel();
    if (_paused) return;
    _mediaWatchdog = Timer(_mediaErrorHold, () {
      if (mounted) _next();
    });
  }

  /// Reloj de seguridad del vídeo: si el reproductor no avisa de que ha
  /// terminado, se pasa igualmente. Un vídeo mudo no puede secuestrar al grupo.
  void _armVideoWatchdog(VideoPlayerController c, Story s) {
    final Duration reported = c.value.duration;
    // Sin duración fiable (VideoCompress no siempre escribe el átomo) se usa la
    // que se guardó al publicar y, si tampoco hay, el tope de un vídeo de
    // historia.
    final Duration base = reported > Duration.zero
        ? reported
        : Duration(
            seconds: s.durationSeconds > 0
                ? s.durationSeconds
                : kStoryMaxVideoDuration.inSeconds,
          );
    _mediaWatchdog?.cancel();
    _mediaWatchdog = Timer(base + _videoWatchdogSlack, () {
      if (mounted && identical(_controller, c)) _next();
    });
  }

  void _onTick() {
    final VideoPlayerController? c = _controller;
    if (c == null || !mounted) return;
    if (c.value.isInitialized &&
        !c.value.isPlaying &&
        !_paused &&
        c.value.position >= c.value.duration &&
        c.value.duration > Duration.zero) {
      _next();
    } else {
      setState(() {});
    }
  }

  void _onImageTick() {
    if (!mounted || !_story.isImage) return;
    final DateTime now = DateTime.now();
    final DateTime? last = _lastImageTick;
    if (last != null && !_paused) {
      _imageElapsed += now.difference(last);
    }
    _lastImageTick = now;
    if (_imageElapsed >= _imageDuration) {
      _next();
    } else {
      setState(() {});
    }
  }

  void _next() {
    if (_index < widget.stories.length - 1) {
      setState(() => _index += 1);
      _load();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _prev() {
    if (_index > 0) {
      setState(() => _index -= 1);
      _load();
    }
  }

  void _pause() {
    // El reloj de seguridad se para con el dedo encima: si siguiera corriendo,
    // mantener pulsado para leer un texto acabaría saltando de historia.
    _mediaWatchdog?.cancel();
    _controller?.pause();
    setState(() => _paused = true);
  }

  void _resume() {
    setState(() => _paused = false);
    if (_mediaError != null) {
      _failMedia(_mediaError!);
      return;
    }
    _lastImageTick = DateTime.now();
    final VideoPlayerController? c = _controller;
    if (c != null && c.value.isInitialized) {
      // Se rearma con lo que QUEDA de vídeo, no con su duración entera.
      final Duration left = c.value.duration - c.value.position;
      _mediaWatchdog?.cancel();
      _mediaWatchdog = Timer(
        (left > Duration.zero ? left : Duration.zero) + _videoWatchdogSlack,
        () {
          if (mounted && identical(_controller, c)) _next();
        },
      );
    }
    c?.play();
    setState(() => _paused = false);
  }

  /// Like (corazón) o Attra (⭐) a la story SIN texto. Ambos registran la
  /// interacción con feedback visual; si ya hay match, va como mensaje al chat.
  Future<void> _react({required bool asAttra}) async {
    if (_sending) return;
    final String id = _story.storyId;
    setState(() {
      _sending = true;
      _reactions[id] = asAttra ? 'attra' : 'like';
    });
    try {
      final StoryReplyResult r =
          await widget.storyService.replyToStory(id, asAttra: asAttra);
      if (!mounted) return;
      // Sin saldo el backend no manda nada (ni degrada el Attra a like): hay
      // que deshacer la estrella optimista o el visor mentiría diciendo que la
      // reacción salió.
      if (r.insufficientAttras) {
        setState(() => _reactions.remove(id));
        _snack('Te has quedado sin Attras ⭐ Consigue más para enviarlo.');
        return;
      }
      _snack(switch (r.outcome) {
        'matched' => '¡Match! Ya podéis chatear 🎉',
        // Con match ya hecho la reacción viaja como mensaje al chat: no cuesta
        // un Attra, así que tampoco se anuncia como tal.
        'message' =>
          r.chargedAttra ? 'Enviaste un Attra ⭐' : 'Respuesta enviada 💬',
        _ => r.chargedAttra
            ? 'Attra enviado ⭐ Si te corresponde, haréis match.'
            : 'Like enviado ❤️ Si te corresponde, haréis match.',
      });
    } on StoryServiceException catch (e) {
      if (mounted) {
        setState(() => _reactions.remove(id));
        _snack(e.message);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendText() async {
    final String text = _reply.text.trim();
    if (_sending || text.isEmpty) return;
    setState(() => _sending = true);
    try {
      final StoryReplyResult r =
          await widget.storyService.replyToStory(_story.storyId, text: text);
      _reply.clear();
      _replyFocus.unfocus();
      if (!mounted) return;
      _snack(switch (r.outcome) {
        'matched' => '¡Match! Ya podéis chatear.',
        'message' => 'Respuesta enviada.',
        _ => 'Mensaje enviado.',
      });
    } on StoryServiceException catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _snack(String m) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(m),
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.surface,
    ));
  }

  Future<void> _openSafety() async {
    final MatchService? service = widget.matchService;
    if (service == null || _isMine) return;
    final Story target = _story;
    _replyFocus.unfocus();
    _pause();
    final SafetyActionResult result = await SafetyActions.showSheet(
      context,
      matchService: service,
      uid: target.ownerUid,
      displayName: target.displayName,
      storyId: target.storyId,
    );
    if (!mounted) return;
    if (result == SafetyActionResult.blocked) {
      Navigator.of(context).pop();
      return;
    }
    _resume();
  }

  @override
  Widget build(BuildContext context) {
    final VideoPlayerController? c = _controller;
    final double progress = _story.isImage
        ? (_imageDuration > Duration.zero
            ? (_imageElapsed.inMilliseconds / _imageDuration.inMilliseconds)
                .clamp(0.0, 1.0)
            : 0.0)
        : (c != null &&
                c.value.isInitialized &&
                c.value.duration > Duration.zero)
            ? (c.value.position.inMilliseconds /
                    c.value.duration.inMilliseconds)
                .clamp(0.0, 1.0)
            : 0.0;

    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: true,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          // Vídeo a pantalla completa (cover) con zonas de toque.
          Positioned.fill(child: _mediaLayer(c)),

          // Degradados superior e inferior para legibilidad.
          const _Scrim(alignment: Alignment.topCenter),
          const _Scrim(alignment: Alignment.bottomCenter),

          // Texto superpuesto en su posición guardada (editor tipo Instagram).
          if (_story.visualOverlays.isNotEmpty) _overlaysLayer(),

          SafeArea(
            child: Column(
              children: <Widget>[
                const SizedBox(height: 6),
                _segments(progress),
                _header(),
                const Spacer(),
                if (!_isMine) _replyBar(),
              ],
            ),
          ),

          if (_paused)
            const Center(
              child: Icon(Icons.play_arrow_rounded,
                  color: Colors.white70, size: 72),
            ),
        ],
      ),
    );
  }

  Widget _mediaLayer(VideoPlayerController? c) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (TapUpDetails d) {
        final double w = MediaQuery.of(context).size.width;
        if (d.globalPosition.dx < w * 0.32) {
          _prev();
        } else {
          _next();
        }
      },
      onLongPressStart: (_) => _pause(),
      onLongPressEnd: (_) => _resume(),
      child: _mediaError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(Icons.hide_image_outlined,
                        color: Colors.white70, size: 48),
                    const SizedBox(height: 12),
                    Text(_mediaError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70)),
                  ],
                ),
              ),
            )
          : (_story.isImage
              ? CachedNetworkImage(
                  imageUrl: _story.imageUrl,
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
              : c != null && c.value.isInitialized
                  ? FittedBox(
                      fit: BoxFit.cover,
                      clipBehavior: Clip.hardEdge,
                      child: SizedBox(
                        width: c.value.size.width,
                        height: c.value.size.height,
                        child: VideoPlayer(c),
                      ),
                    )
                  : const Center(child: AttraWaiting(tone: MercuryTone.pearl))),
    );
  }

  /// Barra de progreso segmentada (una por story del grupo).
  Widget _segments(double progress) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < widget.stories.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    value: i < _index
                        ? 1.0
                        : i == _index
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

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 0),
      child: Row(
        children: <Widget>[
          CircleAvatar(
            radius: 18,
            backgroundColor: Colors.white.withValues(alpha: 0.25),
            child: Text(
              _story.displayName.isNotEmpty
                  ? _story.displayName[0].toUpperCase()
                  : '?',
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(_story.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 15)),
                if (_story.createdAt != null)
                  Text(_timeAgo(_story.createdAt!),
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 12)),
              ],
            ),
          ),
          if (_isMine)
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.white),
              onPressed: _confirmDelete,
            ),
          if (!_isMine && widget.matchService != null)
            IconButton(
              key: const ValueKey<String>('story-viewer-safety'),
              tooltip: 'Reportar o bloquear',
              icon: const Icon(Icons.more_vert, color: Colors.white),
              onPressed: _openSafety,
            ),
          IconButton(
            icon: const Icon(Icons.close_rounded, color: Colors.white),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }

  /// Texto en su posición normalizada (misma referencia que el editor: sobre
  /// el vídeo a pantalla completa).
  Widget _overlaysLayer() {
    final Size size = MediaQuery.of(context).size;
    final double w = size.width;
    final double h = size.height;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          for (final StoryOverlay overlay in _story.visualOverlays)
            _StoryOverlayView(overlay: overlay, canvasSize: Size(w, h)),
        ],
      ),
    );
  }

  Widget _replyBar() {
    final String? reaction = _reactions[_story.storyId];
    return Padding(
      padding: EdgeInsets.fromLTRB(
          12, 4, 12, 10 + MediaQuery.of(context).viewInsets.bottom),
      child: Row(
        children: <Widget>[
          // Pastilla de texto glassy.
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
              ),
              child: TextField(
                controller: _reply,
                focusNode: _replyFocus,
                style: const TextStyle(color: Colors.white),
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _sendText(),
                onTap: _pause,
                decoration: const InputDecoration(
                  hintText: 'Responder…',
                  hintStyle: TextStyle(color: Colors.white70),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          _RoundBtn(
            icon: reaction == 'like'
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            color: Colors.white,
            active: reaction == 'like',
            onTap: _sending ? null : () => _react(asAttra: false),
          ),
          _RoundBtn(
            icon: Icons.star_rounded,
            color: AppColors.gold,
            active: reaction == 'attra',
            onTap: _sending ? null : () => _react(asAttra: true),
          ),
          _RoundBtn(
            icon: Icons.send_rounded,
            color: Colors.white,
            onTap: _sending ? null : _sendText,
          ),
        ],
      ),
    );
  }

  static String _timeAgo(DateTime t) {
    final Duration d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'ahora';
    if (d.inMinutes < 60) return 'hace ${d.inMinutes} min';
    if (d.inHours < 24) return 'hace ${d.inHours} h';
    return 'hace ${d.inDays} d';
  }

  Future<void> _confirmDelete() async {
    _pause();
    // Se fija la historia AHORA: mientras el diálogo está abierto el visor puede
    // pasar de historia solo (el reloj de seguridad de un medio roto no se
    // detiene con el diálogo), y entonces se borraba la que no era.
    final String targetId = _story.storyId;
    final bool ok = await showDialog<bool>(
          context: context,
          builder: (BuildContext context) => AlertDialog(
            title: const Text('Borrar story'),
            content: const Text('Se eliminará para todos.'),
            actions: <Widget>[
              TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancelar')),
              FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Borrar')),
            ],
          ),
        ) ??
        false;
    if (!ok) {
      _resume();
      return;
    }
    try {
      await widget.storyService.deleteStory(targetId);
      if (mounted) Navigator.of(context).maybePop();
    } catch (_) {
      if (mounted) _snack('No se pudo borrar la story.');
    }
  }
}

class _StoryOverlayView extends StatelessWidget {
  const _StoryOverlayView({required this.overlay, required this.canvasSize});

  final StoryOverlay overlay;
  final Size canvasSize;

  @override
  Widget build(BuildContext context) {
    final double width = overlay.type == StoryOverlayType.sticker ? 120 : 240;
    final double height = overlay.type == StoryOverlayType.sticker ? 90 : 92;
    return Positioned(
      left: overlay.x * canvasSize.width - width / 2,
      top: overlay.y * canvasSize.height - height / 2,
      width: width,
      height: height,
      child: Transform.rotate(
        angle: overlay.rotation,
        child: Transform.scale(
          scale: overlay.scale,
          child: _StoryOverlayContent(overlay: overlay),
        ),
      ),
    );
  }
}

class _StoryOverlayContent extends StatelessWidget {
  const _StoryOverlayContent({required this.overlay});

  final StoryOverlay overlay;

  @override
  Widget build(BuildContext context) {
    if (overlay.type == StoryOverlayType.sticker) {
      return Center(
        child: Text(overlay.text, style: const TextStyle(fontSize: 48)),
      );
    }

    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
        textAlign: _textAlign(overlay.align),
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
    );
  }

  TextAlign _textAlign(StoryOverlayAlign align) {
    return switch (align) {
      StoryOverlayAlign.left => TextAlign.left,
      StoryOverlayAlign.center => TextAlign.center,
      StoryOverlayAlign.right => TextAlign.right,
    };
  }
}

/// Degradado de legibilidad arriba/abajo.
class _Scrim extends StatelessWidget {
  const _Scrim({required this.alignment});
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final bool top = alignment == Alignment.topCenter;
    return IgnorePointer(
      child: Align(
        alignment: alignment,
        child: Container(
          height: top ? 160 : 220,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: top ? Alignment.topCenter : Alignment.bottomCenter,
              end: top ? Alignment.bottomCenter : Alignment.topCenter,
              colors: <Color>[
                Colors.black.withValues(alpha: 0.55),
                Colors.transparent,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón circular glassy de la barra de respuesta.
class _RoundBtn extends StatelessWidget {
  const _RoundBtn({
    required this.icon,
    required this.color,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      iconSize: 26,
      icon: Icon(icon, color: active ? color : Colors.white),
    );
  }
}
