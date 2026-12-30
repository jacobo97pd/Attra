import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';

import '../../../theme/attra_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../widgets/attra_motion.dart';
import '../domain/intro_media.dart';

/// Reproductor del AUDIO de presentación de un perfil (público): botón
/// play/pausa + barra de progreso + duración. Autónomo (gestiona su propio
/// AudioPlayer y lo libera en dispose).
class IntroAudioPlayer extends StatefulWidget {
  const IntroAudioPlayer(
      {super.key, required this.audio, this.label, this.compact = false});

  final IntroAudio audio;
  final bool compact;

  /// Texto opcional encima (p. ej. "Audio de presentación").
  final String? label;

  @override
  State<IntroAudioPlayer> createState() => _IntroAudioPlayerState();
}

class _IntroAudioPlayerState extends State<IntroAudioPlayer> {
  final AudioPlayer _player = AudioPlayer();
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      await _player.setUrl(widget.audio.url);
      _player.playerStateStream.listen((PlayerState s) {
        if (s.processingState == ProcessingState.completed) {
          _player.pause();
          _player.seek(Duration.zero);
        }
      });
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final int s = d.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Duration total = Duration(milliseconds: widget.audio.durationMs);

    if (_failed) {
      return TextButton.icon(
          icon: const Icon(Icons.refresh),
          label: const Text('Reintentar audio'),
          onPressed: () {
            setState(() => _failed = false);
            _init();
          });
    }
    if (widget.compact) {
      return DecoratedBox(
          decoration: BoxDecoration(
              color: const Color(0xAA33323A),
              border: Border.all(color: Colors.white38),
              borderRadius: BorderRadius.circular(40)),
          child: StreamBuilder<PlayerState>(
              stream: _player.playerStateStream,
              builder: (context, snap) {
                final playing = snap.data?.playing ?? false;
                return TextButton(
                    style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 52),
                        padding: const EdgeInsets.symmetric(horizontal: 10)),
                    onPressed: !_ready
                        ? null
                        : () => playing ? _player.pause() : _player.play(),
                    child: Row(children: [
                      Icon(playing ? Icons.pause : Icons.play_arrow,
                          semanticLabel: playing ? 'Pausar' : 'Reproducir'),
                      Expanded(
                          child: StreamBuilder<Duration>(
                              stream: _player.positionStream,
                              builder: (context, pos) {
                                final progress =
                                    (pos.data?.inMilliseconds ?? 0) /
                                        (total.inMilliseconds > 0
                                            ? total.inMilliseconds
                                            : 1);
                                const heights = [
                                  6,
                                  12,
                                  21,
                                  28,
                                  17,
                                  7,
                                  11,
                                  18,
                                  30,
                                  21,
                                  9,
                                  15,
                                  23,
                                  12,
                                  6
                                ];
                                return Row(children: [
                                  for (int i = 0; i < heights.length; i++)
                                    Expanded(
                                        child: Center(
                                            child: Container(
                                                height: heights[i].toDouble(),
                                                width: 2,
                                                color: i / heights.length <
                                                        progress
                                                    ? const Color(0xFFB39FFF)
                                                    : Colors.white))),
                                ]);
                              })),
                      const SizedBox(width: 6),
                      Flexible(child: FittedBox(child: Text(_fmt(total)))),
                    ]));
              }));
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: context.colors.surfaceHigh,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: context.colors.surfaceLine),
      ),
      child: Row(
        children: <Widget>[
          StreamBuilder<PlayerState>(
            stream: _player.playerStateStream,
            builder: (BuildContext context, AsyncSnapshot<PlayerState> snap) {
              final bool playing = snap.data?.playing ?? false;
              return AttraPressFeedback(
                enabled: _ready,
                child: IconButton.filledTonal(
                  tooltip: playing
                      ? 'Pausar presentación'
                      : 'Reproducir presentación',
                  onPressed: !_ready
                      ? null
                      : () => playing ? _player.pause() : _player.play(),
                  constraints:
                      const BoxConstraints(minWidth: 48, minHeight: 48),
                  icon: Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 26),
                ),
              );
            },
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (widget.label != null) ...<Widget>[
                  Row(
                    children: <Widget>[
                      Icon(Icons.graphic_eq_rounded,
                          size: 14, color: context.colors.accent),
                      const SizedBox(width: 6),
                      Text(widget.label!,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: context.colors.textSecondary)),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
                StreamBuilder<Duration>(
                  stream: _player.positionStream,
                  builder:
                      (BuildContext context, AsyncSnapshot<Duration> posSnap) {
                    final Duration pos = posSnap.data ?? Duration.zero;
                    final Duration dur = _player.duration ?? total;
                    final double value = dur.inMilliseconds == 0
                        ? 0
                        : (pos.inMilliseconds / dur.inMilliseconds)
                            .clamp(0.0, 1.0);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: value,
                            minHeight: 4,
                            backgroundColor: context.colors.surfaceLine,
                            color: context.colors.accent,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          pos > Duration.zero ? _fmt(pos) : _fmt(dur),
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: context.colors.textMuted),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Reproductor del VÍDEO de presentación (público): muestra el primer frame y,
/// al tocar, reproduce en bucle con sonido. Autónomo (gestiona su controller).
class IntroVideoPlayer extends StatefulWidget {
  const IntroVideoPlayer({super.key, required this.video});

  final IntroVideo video;

  @override
  State<IntroVideoPlayer> createState() => _IntroVideoPlayerState();
}

class _IntroVideoPlayerState extends State<IntroVideoPlayer> {
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final VideoPlayerController c =
        VideoPlayerController.networkUrl(Uri.parse(widget.video.url));
    _controller = c;
    try {
      await c.initialize();
      await c.setLooping(true);
      if (mounted) setState(() => _ready = true);
    } catch (_) {/* sin vídeo si falla */}
  }

  void _toggle() {
    final VideoPlayerController? c = _controller;
    if (c == null || !_ready) return;
    setState(() {
      if (c.value.isPlaying) {
        c.pause();
      } else {
        _started = true;
        c.play();
      }
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final VideoPlayerController? c = _controller;
    final bool playing = c?.value.isPlaying ?? false;

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      child: AspectRatio(
        aspectRatio: 3 / 4,
        // El área entera del vídeo es el objetivo de toque (GestureDetector,
        // no un IconButton): el escalado va alrededor de él para que tocar en
        // cualquier punto, no solo sobre el círculo de play, confirme el
        // toque antes de que cambie el icono.
        child: AttraPressFeedback(
          child: GestureDetector(
            onTap: _toggle,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (_ready && c != null)
                  FittedBox(
                    fit: BoxFit.cover,
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(
                      width: c.value.size.width,
                      height: c.value.size.height,
                      child: VideoPlayer(c),
                    ),
                  )
                else
                  ColoredBox(color: context.colors.surfaceHigh),

                // Botón play/pausa superpuesto (se oculta mientras reproduce).
                if (!playing)
                  Center(
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.85),
                            width: 2),
                      ),
                      child: Icon(
                        _started
                            ? Icons.play_arrow_rounded
                            : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 38,
                      ),
                    ),
                  ),

                // Etiqueta.
                Positioned(
                  left: 10,
                  top: 10,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusPill),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(Icons.videocam_rounded,
                            size: 13, color: Colors.white),
                        SizedBox(width: 5),
                        Text('Vídeo',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600)),
                      ],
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
