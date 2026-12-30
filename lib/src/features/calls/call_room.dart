import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' show RTCVideoViewObjectFit;
import 'package:livekit_client/livekit_client.dart' as lk;

import '../../widgets/attra_violet.dart';
import 'room_media.dart';

/// Mounted only while the mutually accepted session is active. The parent
/// owns the countdown and consent votes, including after a page refresh.
class CallRoom extends StatefulWidget {
  const CallRoom({
    super.key,
    required this.name,
    required this.photoUrl,
    required this.video,
    required this.local,
    required this.credentials,
    required this.remaining,
    required this.extensionRequested,
    required this.peerWantsExtension,
    required this.onExtend,
    required this.onLeave,
    required this.onSafety,
    required this.onDemoPeerExtend,
  });

  final String name;
  final String photoUrl;
  final bool video;
  final bool local;
  final Future<({String url, String token})> Function() credentials;
  final int remaining;
  final bool extensionRequested;
  final bool peerWantsExtension;
  final VoidCallback onExtend;
  final VoidCallback onLeave;
  final VoidCallback onSafety;
  final VoidCallback onDemoPeerExtend;

  @override
  State<CallRoom> createState() => _CallRoomState();
}

class _CallRoomState extends State<CallRoom> with WidgetsBindingObserver {
  RoomMedia? _media;
  bool _busy = false;
  bool _left = false;
  bool _demoMic = true;
  bool _demoCamera = true;
  bool _failed = false;
  bool get _finished => _left || widget.remaining <= 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!widget.local && !_finished) unawaited(_connect());
  }

  @override
  void didUpdateWidget(CallRoom oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_finished) _stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.local &&
        (state == AppLifecycleState.detached ||
            state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden)) {
      _leave();
    }
  }

  void _stop() {
    final active = _media;
    _media = null;
    if (active != null) unawaited(active.close());
  }

  void _leave() {
    if (!mounted || _left) return;
    _stop();
    setState(() => _left = true);
    widget.onLeave();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_busy || widget.local || _finished) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final result = await widget.credentials();
      if (!mounted || _finished) return;
      final room = RoomMedia(
        changed: () {
          if (mounted && !_finished) setState(() {});
        },
        ended: _leave,
      );
      _media = room;
      await room.connect(result.url, result.token, video: widget.video);
    } catch (_) {
      _stop();
      _failed = true;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Salida de audio y cámara trasera: un fallo aquí no corta la llamada.
  Future<void> _adjust(Future<void> Function(RoomMedia media) change) async {
    final media = _media;
    if (_busy || _finished || media == null) return;
    setState(() => _busy = true);
    try {
      await change(media);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
            content: Text('No se pudo cambiar. Vuelve a intentarlo.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(bool camera) async {
    if (_busy || _finished) return;
    if (widget.local) {
      setState(() {
        if (camera) {
          _demoCamera = !_demoCamera;
        } else {
          _demoMic = !_demoMic;
        }
      });
      return;
    }
    setState(() => _busy = true);
    try {
      await _media?.toggle(video: camera);
    } catch (_) {
      // If a mute action fails, stop capture instead of pretending it worked.
      _stop();
      _failed = true;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _time {
    final seconds = widget.remaining < 0 ? 0 : widget.remaining;
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  String get _status {
    if (_finished) return 'Llamada finalizada';
    if (widget.local) return 'Simulación · sin cámara ni micrófono';
    if (_failed) return 'No se pudo conectar. Comprueba los permisos y la red.';
    if (_media?.reconnecting ?? false) return 'Reconectando…';
    if (!(_media?.ready ?? false)) return 'Conectando…';
    if (!(_media?.hasPeer ?? false)) return 'Esperando a ${widget.name}…';
    return widget.video ? 'Videollamada en curso' : 'Llamada de voz en curso';
  }

  Widget _video(lk.VideoTrack track) => IgnorePointer(
      child: lk.VideoTrackRenderer(track,
          key: ObjectKey(track),
          fit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover));

  Widget _controls() {
    final enabled =
        !_finished && !_busy && (widget.local || (_media?.ready ?? false));
    final mic = widget.local ? _demoMic : _media?.microphone ?? false;
    final cam = widget.local ? _demoCamera : _media?.camera ?? false;
    final native = !widget.local && !kIsWeb;
    final speaker = _media?.speaker ?? true;
    return Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
      VioletCircle(
          mic ? Icons.mic_none_rounded : Icons.mic_off_outlined,
          mic ? 'Silenciar' : 'Activar micrófono',
          enabled ? () => _toggle(false) : null,
          selected: !mic,
          size: 56),
      IconButton(
        key: const ValueKey('call-hangup'),
        tooltip: 'Colgar',
        onPressed: _left ? null : _leave,
        style: IconButton.styleFrom(
            backgroundColor: const Color(0xFFFF515E),
            foregroundColor: Colors.white,
            minimumSize: const Size.square(68),
            shape: const CircleBorder()),
        icon: const Icon(Icons.call_end_rounded, size: 34),
      ),
      if (native && !widget.video)
        VioletCircle(
            speaker ? Icons.volume_up_rounded : Icons.hearing_rounded,
            speaker ? 'Usar auricular' : 'Usar altavoz',
            enabled ? () => _adjust((m) => m.toggleSpeaker()) : null,
            selected: !speaker,
            size: 56),
      if (native && widget.video)
        VioletCircle(Icons.cameraswitch_outlined, 'Girar cámara',
            enabled && cam ? () => _adjust((m) => m.flipCamera()) : null,
            size: 56),
      if (widget.video)
        VioletCircle(
            cam ? Icons.videocam_outlined : Icons.videocam_off_outlined,
            cam ? 'Apagar cámara' : 'Encender cámara',
            enabled ? () => _toggle(true) : null,
            selected: !cam,
            size: 56)
      else
        VioletCircle(
            Icons.shield_outlined, 'Bloquear o denunciar', widget.onSafety,
            size: 56),
    ]);
  }

  Widget _details() {
    final waiting = widget.extensionRequested;
    final asked = widget.peerWantsExtension;
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 36,
                  height: 1.1,
                  letterSpacing: -1,
                  fontWeight: FontWeight.w900,
                  color: Colors.white)),
          const SizedBox(height: 6),
          Text(_status,
              style: const TextStyle(color: Colors.white, fontSize: 15)),
          if (!_finished) ...[
            const SizedBox(height: 16),
            if (_failed)
              FilledButton(
                  onPressed: _connect,
                  style: violetButton(),
                  child: const Text('Volver a conectar'))
            else if (_media?.hasAudio == false)
              FilledButton(
                  onPressed: _media?.startAudio,
                  style: violetButton(),
                  child: const Text('Escuchar llamada'))
            else ...[
              if (asked && !waiting)
                Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('${widget.name} quiere seguir hablando.',
                        style: const TextStyle(color: Colors.white))),
              if (waiting)
                const Text('Esperando que acepte la ampliación…',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(color: violet, fontWeight: FontWeight.bold))
              else
                FilledButton.icon(
                    key: const ValueKey('call-extend'),
                    onPressed: widget.onExtend,
                    style: violetButton(),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(asked ? 'Aceptar 3 min más' : 'Ampliar 3 min',
                        textAlign: TextAlign.center)),
              if (widget.local && !asked)
                TextButton(
                    key: const ValueKey('call-peer-extend'),
                    onPressed: widget.onDemoPeerExtend,
                    style: TextButton.styleFrom(
                        foregroundColor: violet,
                        minimumSize: const Size(0, 48)),
                    child: Text(
                        'Simular a ${widget.name} · ${waiting ? "Aceptar" : "Pedir 3 min"}',
                        textAlign: TextAlign.center)),
            ],
          ],
        ]);
  }

  @override
  Widget build(BuildContext context) {
    final other = _media?.remote;
    final self = _media?.self;
    return Stack(fit: StackFit.expand, children: [
      if (other != null)
        _video(other)
      else
        VioletPhoto(widget.photoUrl, widget.name),
      const DecoratedBox(
          decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
            Color(0xA1090810),
            Colors.transparent,
            Color(0x240C0916),
            Color(0xF40C0B14),
            night
          ],
                  stops: [
            0,
            .24,
            .43,
            .8,
            1
          ]))),
      SafeArea(
          child: Padding(
              padding: const EdgeInsets.fromLTRB(17, 8, 17, 14),
              child: Column(children: [
                Row(children: [
                  const Expanded(
                      child: VioletTitle('attra', white: true, size: 32)),
                  Flexible(
                      flex: 2,
                      child: Align(
                          alignment: Alignment.centerRight,
                          child: Container(
                              decoration: BoxDecoration(
                                  color: const Color(0xBB171622),
                                  borderRadius: BorderRadius.circular(32),
                                  border: Border.all(color: Colors.white24)),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 9),
                              child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                            widget.video
                                                ? Icons.videocam_rounded
                                                : Icons.call_rounded,
                                            size: 20,
                                            color: violet),
                                        const SizedBox(width: 8),
                                        Text(_time,
                                            semanticsLabel: 'Quedan $_time',
                                            style: TextStyle(
                                                color: widget.remaining <= 20
                                                    ? violet
                                                    : Colors.white,
                                                fontSize: 19,
                                                fontWeight: FontWeight.w700,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures()
                                                ])),
                                      ]))))),
                  const SizedBox(width: 10),
                  VioletCircle(
                      Icons.more_horiz_rounded, 'Seguridad', widget.onSafety),
                ]),
                if (self != null && MediaQuery.sizeOf(context).height > 490)
                  Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: SizedBox(
                                  width: 92,
                                  height: 124,
                                  child: _video(self))))),
                Expanded(
                    child: Align(
                        alignment: Alignment.bottomCenter,
                        child: SingleChildScrollView(
                            reverse: true,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            child: _details()))),
                _controls(),
              ]))),
    ]);
  }
}
