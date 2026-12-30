import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

/// Pide los permisos antes de confirmar la entrada: el contador empieza cuando
/// los dos confirman y el aviso de iOS no debe gastar ese tiempo.
Future<bool> prepareCallMedia({required bool video}) async {
  final tracks = <lk.LocalTrack>[];
  try {
    tracks.add(await lk.LocalAudioTrack.create());
    if (video) tracks.add(await lk.LocalVideoTrack.createCameraTrack());
    return true;
  } catch (_) {
    return false;
  } finally {
    for (final track in tracks) {
      try {
        await track.stop();
        await track.dispose();
      } catch (_) {
        // La captura ya estaba cerrada.
      }
    }
  }
}

/// One room per accepted call. Keep short-lived credentials out of app state.
/// The caller must discard this object after leaving or a failed connection.
class RoomMedia {
  RoomMedia({required this.changed, required this.ended});

  final VoidCallback changed;
  final VoidCallback ended;
  static const _cameraOptions = lk.CameraCaptureOptions(
    params: lk.VideoParametersPresets.h360_43,
    maxFrameRate: 24,
  );

  final _room = lk.Room(
    roomOptions: const lk.RoomOptions(
      adaptiveStream: true,
      dynacast: true,
      defaultCameraCaptureOptions: _cameraOptions,
    ),
  );
  final _tracks = <lk.LocalTrack>[];
  lk.EventsListener<lk.RoomEvent>? _events;
  bool _closed = false;
  bool _connected = false;
  bool _video = false;
  bool _speaker = true;
  bool _front = true;

  bool get ready => !_closed && _connected;
  bool get hasPeer => _room.remoteParticipants.isNotEmpty;
  bool get reconnecting =>
      _room.connectionState == lk.ConnectionState.reconnecting;
  bool get hasAudio => _room.canPlaybackAudio;
  Future<void> startAudio() => _room.startAudio();
  bool get microphone => _room.localParticipant?.isMicrophoneEnabled() ?? false;
  bool get speaker => _speaker;
  bool get camera => _room.localParticipant?.isCameraEnabled() ?? false;
  lk.VideoTrack? get self => camera
      ? _room.localParticipant?.videoTrackPublications.firstOrNull?.track
      : null;
  lk.VideoTrack? get remote {
    if (!_video) return null;
    final peer = _room.remoteParticipants.values.firstOrNull;
    if (peer == null || !peer.isCameraEnabled()) return null;
    return peer.videoTrackPublications
        .where((publication) => publication.source == lk.TrackSource.camera)
        .firstOrNull
        ?.track;
  }

  void _changed() {
    if (_closed) return;
    if (_room.isRecording || _room.remoteParticipants.length > 1) {
      ended();
    } else {
      changed();
    }
  }

  Future<void> connect(String url, String token, {required bool video}) async {
    _video = video;
    _events = _room.createListener()
      ..on<lk.RoomDisconnectedEvent>((_) {
        if (!_closed && _connected) ended();
      })
      ..on<lk.ParticipantDisconnectedEvent>((_) {
        if (!_closed && !reconnecting) ended();
      });
    _room.addListener(_changed);
    // La salida de audio se comparte entre salas: cada llamada empieza en
    // altavoz aunque la anterior acabase en el auricular.
    if (!kIsWeb && !lk.Hardware.instance.preferSpeakerOutput) {
      await _room.setSpeakerOn(true);
    }
    if (_closed) return;
    await _room.connect(url, token);
    if (_closed) return;
    if (_room.isRecording || _room.remoteParticipants.length > 1) {
      ended();
      return;
    }
    _connected = true;
    final me = _room.localParticipant;
    if (me == null) throw StateError('No se pudo entrar en la sala.');

    // A user can hang up while a system permission dialog is still open.
    // Always check after obtaining each track, before publishing any media.
    final audio = await lk.LocalAudioTrack.create();
    if (!_retain(audio)) return;
    if (video) {
      final cam = await lk.LocalVideoTrack.createCameraTrack(_cameraOptions);
      if (!_retain(cam)) return;
      await me.publishVideoTrack(cam);
      if (_closed) return;
    }
    await me.publishAudioTrack(audio);
  }

  bool _retain(lk.LocalTrack track) {
    if (_closed) {
      unawaited(_stop(track));
      return false;
    }
    _tracks.add(track);
    return true;
  }

  Future<void> toggle({required bool video}) async {
    final me = _room.localParticipant;
    if (!ready || me == null) return;
    if (video) {
      if (!_video) return;
      await me.setCameraEnabled(!camera);
    } else {
      await me.setMicrophoneEnabled(!microphone);
    }
    if (_closed) {
      for (final track in _tracks) {
        unawaited(_stop(track));
      }
    }
  }

  /// Altavoz o auricular. Unos cascos conectados tienen siempre prioridad.
  Future<void> toggleSpeaker() async {
    if (!ready || kIsWeb) return;
    await _room.setSpeakerOn(!_speaker);
    _speaker = !_speaker;
  }

  Future<void> flipCamera() async {
    final track =
        _room.localParticipant?.videoTrackPublications.firstOrNull?.track;
    if (!ready || !camera || track is! lk.LocalVideoTrack) return;
    await track.setCameraPosition(
        _front ? lk.CameraPosition.back : lk.CameraPosition.front);
    _front = !_front;
    if (_closed) unawaited(_stop(track));
  }

  Future<void> _stop(lk.LocalTrack track) async {
    try {
      track.mediaStreamTrack.enabled = false;
      await track.stop();
    } catch (_) {
      // The SDK may have stopped this track during disconnect.
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _room.removeListener(_changed);
    // Stop input immediately, independently of signalling or network delays.
    for (final track in _tracks) {
      unawaited(_stop(track));
    }
    try {
      await _events?.dispose();
      await _room.disconnect();
    } catch (_) {
      // The network or the other participant may have ended the call first.
    } finally {
      await _room.dispose();
    }
  }
}
