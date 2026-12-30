import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:geolocator/geolocator.dart' show Geolocator;
import '../../widgets/attra_violet.dart';
import '../live/presentation/live_wakelock.dart';
import '../match/data/match_service.dart';
import '../profile/domain/profile_summary.dart';
import 'call_service.dart';
import 'call_room.dart';
import 'room_media.dart';

String callWhen(int at, int now) {
  if (at <= now) return 'Ahora';
  final d = DateTime.fromMillisecondsSinceEpoch(at);
  final same = DateUtils.isSameDay(d, DateTime.fromMillisecondsSinceEpoch(now));
  String two(int v) => v.toString().padLeft(2, '0');
  return '${same ? 'Hoy' : '${two(d.day)}/${two(d.month)}'} · ${two(d.hour)}:${two(d.minute)}';
}

class CallPanel extends StatefulWidget {
  const CallPanel(
      {super.key,
      required this.id,
      required this.uid,
      required this.other,
      required this.service,
      required this.matches,
      this.prepare = prepareCallMedia});
  final Future<bool> Function({required bool video}) prepare;
  final String id, uid;
  final ProfileSummary other;
  final CallService service;
  final MatchService matches;
  @override
  State<CallPanel> createState() => _CallPanelState();
}

class _CallPanelState extends State<CallPanel> with WidgetsBindingObserver {
  CallView? state;
  DateTime? slot;
  bool video = false,
      busy = false,
      reading = false,
      stopped = false,
      leaving = false;
  int epoch = 0, ticks = 0, delta = 0;
  bool foreground = true, denied = false;
  final awake = LiveWakelock();
  // El consentimiento de otro dispositivo no abre la cámara de este.
  int? joinedVersion;
  Timer? timer;
  String? issue;
  final scroll = ScrollController();
  String get name => widget.other.displayName;
  int get now => DateTime.now().millisecondsSinceEpoch + delta;
  bool get local => widget.service.local;
  bool get inRoom =>
      state?.phase == 'active' && !stopped && joinedVersion == state?.version;

  /// Sin esto, iOS bloquea la pantalla a mitad de la conversación, la app pasa
  /// a segundo plano y la llamada se cuelga sola.
  void _keepAwake() {
    final s = state;
    final waiting =
        s?.phase == 'accepted' && (s?.ready.contains(widget.uid) ?? false);
    unawaited(awake.update(
        keepAwake: !local && !leaving && foreground && (inRoom || waiting)));
  }

  /// En el móvil, los permisos se piden antes de confirmar la entrada.
  Future<void> _join() async {
    if (busy || leaving) return;
    if (!kIsWeb && !local) {
      setState(() {
        busy = true;
        issue = null;
        denied = false;
      });
      final ok = await widget.prepare(video: state?.video ?? false);
      if (!mounted) return;
      setState(() {
        busy = false;
        denied = !ok;
        if (!ok) {
          issue = state?.video == true
              ? 'Attra necesita el micrófono y la cámara para esta llamada. Actívalos en Ajustes y vuelve a entrar.'
              : 'Attra necesita el micrófono para esta llamada. Actívalo en Ajustes y vuelve a entrar.';
        }
      });
      if (!ok) return;
    }
    await _send('join');
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _send('read');
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) _keepAwake();
      if (!mounted || !foreground || leaving) return;
      final s = state;
      ticks++;
      if (s != null && (inRoom || s.phase == 'accepted')) setState(() {});
      if (!busy &&
          !reading &&
          (ticks % 3 == 0 || (inRoom && now >= s!.endsAt))) {
        _send('read');
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    foreground = lifecycle == AppLifecycleState.resumed;
    if (foreground && !busy && !leaving) _send('read');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    unawaited(awake.release());
    scroll.dispose();
    final s = state;
    if (s != null && s.phase == 'active' && !leaving && !stopped) {
      unawaited(_cleanup(s));
    }
    super.dispose();
  }

  Future<void> _cleanup(CallView s) async {
    try {
      await widget.service.send(widget.id, 'leave', s.version);
    } catch (_) {}
  }

  Future<void> _send(String action, {bool peer = false}) async {
    final read = action == 'read';
    final exit = action == 'leave';
    if (leaving || (busy && !exit) || (read && reading)) return;
    if (read) reading = true;
    final stamp = ++epoch;
    final prev = state;
    if (!read) {
      setState(() {
        busy = true;
        issue = null;
        denied = false;
        if (exit) stopped = true;
      });
    }
    try {
      final r = await widget.service.send(widget.id, action, prev?.version ?? 0,
          at: slot?.millisecondsSinceEpoch ?? 0, video: video, peer: peer);
      if (!mounted || stamp != epoch) return;
      final changed = prev?.phase != r.phase || prev?.version != r.version;
      setState(() {
        state = r;
        if (action == 'join' && !peer) joinedVersion = r.version;
        if (!r.ready.contains(widget.uid) || r.phase == 'decision') {
          joinedVersion = null;
        }
        delta = r.now - DateTime.now().millisecondsSinceEpoch;
        if (changed) {
          slot = null;
          video = r.video;
          stopped = false;
          if (scroll.hasClients) scroll.jumpTo(0);
        }
        if (!read || changed || prev == null) issue = null;
      });
    } catch (e) {
      if (!mounted || stamp != epoch) return;
      setState(() {
        issue = switch (e) {
          FirebaseFunctionsException(code: 'deadline-exceeded')
              when widget.service.pilot =>
            'La hora elegida supera la duración del piloto. Prueba ahora.',
          FirebaseFunctionsException(code: 'unavailable') =>
            'El servicio de llamadas no está disponible. Comprueba la red y vuelve a intentarlo.',
          FirebaseFunctionsException(code: 'resource-exhausted') =>
            'Se han hecho demasiados intentos. Espera unos minutos.',
          FirebaseFunctionsException(code: 'not-found' || 'unimplemented') =>
            'Llamadas aún no está disponible en este servidor.',
          FirebaseFunctionsException(
            code: 'permission-denied' || 'unauthenticated'
          ) =>
            widget.service.pilot
                ? 'La prueba ha terminado o esta invitación ya no es válida.'
                : 'No hay acceso a este match.',
          FirebaseFunctionsException(
            code: 'failed-precondition' || 'aborted'
          ) =>
            'La propuesta ha cambiado. Revisa el estado antes de continuar.',
          _ =>
            'No se ha podido confirmar el cambio. Comprueba tu conexión e inténtalo de nuevo.'
        };
        if (inRoom &&
            (e is FirebaseFunctionsException &&
                ['permission-denied', 'unauthenticated', 'not-found']
                    .contains(e.code))) {
          stopped = true;
        }
      });
    } finally {
      if (read) reading = false;
      if (mounted && stamp == epoch && !read) setState(() => busy = false);
    }
  }

  Future<void> _close() async {
    if (leaving) return;
    if (inRoom) {
      await _send('leave');
      return;
    }
    if (state?.phase == 'accepted' &&
        (state?.ready.contains(widget.uid) ?? false)) {
      await _send('cancel');
      if (!mounted || issue != null) return;
    }
    if (!mounted) return;
    leaving = true;
    Navigator.of(context).pop();
  }

  Future<void> _safety() async {
    final result = await showModalBottomSheet<String>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        builder: (c) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (inRoom)
                ListTile(
                    leading: const Icon(Icons.call_end),
                    title: const Text('Colgar ahora'),
                    onTap: () => Navigator.pop(c, 'stop')),
              ListTile(
                  leading: const Icon(Icons.block),
                  title: const Text('Bloquear perfil'),
                  onTap: () => Navigator.pop(c, 'block')),
              ListTile(
                  leading: const Icon(Icons.flag_outlined),
                  title: const Text('Denunciar perfil'),
                  onTap: () => Navigator.pop(c, 'report')),
              ListTile(
                  leading: const Icon(Icons.person_remove_outlined),
                  title: const Text('Deshacer match'),
                  onTap: () => Navigator.pop(c, 'unmatch')),
              ListTile(
                  title: const Text('Volver'), onTap: () => Navigator.pop(c)),
            ])));
    if (!mounted || result == null) return;
    if (inRoom) {
      unawaited(_send('leave'));
    }
    if (result == 'stop') return;
    String? reason;
    if (result == 'report') {
      reason = await showModalBottomSheet<String>(
          context: context,
          showDragHandle: true,
          builder: (c) => SafeArea(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (final item in [
                  'Acoso o amenazas',
                  'Identidad falsa',
                  'Posible menor de edad',
                  'Contenido sexual no solicitado',
                  'Otro comportamiento inapropiado'
                ])
                  ListTile(
                      title: Text(item), onTap: () => Navigator.pop(c, item))
              ])));
      if (reason == null || !mounted) return;
    }
    final label = switch (result) {
      'block' => 'Bloquear',
      'report' => 'Denunciar',
      _ => 'Deshacer match'
    };
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: Text('¿$label?'),
                content: Text(local
                    ? 'Solo se aplicará en esta prueba.'
                    : widget.service.pilot && result == 'report'
                        ? 'Se cerrará el piloto y se guardará el motivo para el administrador de la prueba.'
                        : reason ?? 'Se cerrará esta conexión con $name.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Cancelar')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: Text(label))
                ]));
    if (ok != true || !mounted) return;
    try {
      if (result == 'block') {
        await widget.matches.blockUser(widget.other.uid);
      } else if (result == 'report') {
        await widget.matches.reportUser(
            reportedUid: widget.other.uid, reason: reason!, matchId: widget.id);
      } else {
        await widget.matches.unmatch(widget.id);
      }
      if (!mounted) return;
      if (result == 'report' && !widget.service.pilot) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(local ? 'Denuncia simulada.' : 'Denuncia enviada.')));
      } else {
        leaving = true;
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('No se pudo completar la acción. Vuelve a intentarlo.')));
      }
    }
  }

  Future<void> _pick() async {
    final today = DateTime.fromMillisecondsSinceEpoch(now);
    final day = await showDatePicker(
        context: context,
        initialDate: today,
        firstDate: today,
        lastDate: today.add(const Duration(days: 7)));
    if (!mounted || day == null) return;
    final t = await showTimePicker(
        context: context,
        initialTime:
            TimeOfDay.fromDateTime(today.add(const Duration(hours: 1))));
    if (!mounted || t == null) return;
    final date = DateTime(day.year, day.month, day.day, t.hour, t.minute);
    if (date.millisecondsSinceEpoch <= now) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Elige una hora futura.')));
      return;
    }
    setState(() => slot = date);
  }

  Widget _primary(String title, String action, IconData icon,
          {bool peer = false}) =>
      Padding(
          padding: const EdgeInsets.only(top: 12),
          child: FilledButton.icon(
              style: violetButton(),
              onPressed: busy
                  ? null
                  : () => action == 'join' && !peer
                      ? _join()
                      : _send(action, peer: peer),
              icon: Icon(icon),
              label: Text(title, textAlign: TextAlign.center)));
  Widget _link(String title, String action, {bool peer = false}) => TextButton(
      style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white54,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          textStyle:
              const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      onPressed: busy ? null : () => _send(action, peer: peer),
      child: Text(title, textAlign: TextAlign.center));
  Widget _copy(String text) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Text(text,
          style: const TextStyle(
              color: Colors.white70, fontSize: 16, height: 1.35)));
  Widget _choice(
          String title, IconData icon, bool selected, VoidCallback action) =>
      Semantics(
        selected: selected,
        child: OutlinedButton.icon(
            onPressed: busy ? null : action,
            icon: Icon(icon, size: 20),
            label: Text(title, textAlign: TextAlign.center),
            style: OutlinedButton.styleFrom(
                backgroundColor: selected
                    ? violet.withValues(alpha: .18)
                    : Colors.white.withValues(alpha: .045),
                foregroundColor:
                    selected ? const Color(0xffcbbfff) : Colors.white,
                minimumSize: const Size(0, 52),
                textStyle:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                side: BorderSide(
                    color: selected ? violet : Colors.white24,
                    width: selected ? 1.5 : 1),
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 12))),
      );

  Widget _choicePair(String group, Widget first, Widget second) => Semantics(
        container: true,
        explicitChildNodes: true,
        label: group,
        child: LayoutBuilder(builder: (context, box) {
          final size = MediaQuery.textScalerOf(context).scale(16);
          if (box.maxWidth < 17 * size) {
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  first,
                  const SizedBox(height: 8),
                  second,
                ]);
          }
          return Row(children: [
            Expanded(child: first),
            const SizedBox(width: 8),
            Expanded(child: second),
          ]);
        }),
      );

  Widget _summary(String title, bool withVideo) => Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 15),
        margin: const EdgeInsets.only(top: 14, bottom: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: violet.withValues(alpha: .1),
          border: Border.all(color: violet.withValues(alpha: .22)),
        ),
        child: Row(children: [
          Icon(withVideo ? Icons.videocam_outlined : Icons.call_outlined,
              color: violet, size: 24),
          const SizedBox(width: 12),
          Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                      height: 1.3,
                      color: Colors.white))),
        ]),
      );

  Widget _demo(List<Widget> buttons) => Container(
      padding: const EdgeInsets.all(10),
      margin: const EdgeInsets.only(top: 12, bottom: 6),
      decoration: BoxDecoration(
          color: Colors.white10, borderRadius: BorderRadius.circular(20)),
      child: Column(children: [
        Text('Simular respuesta de $name',
            style: const TextStyle(color: violet, fontWeight: FontWeight.bold)),
        Wrap(alignment: WrapAlignment.center, children: buttons)
      ]));
  List<Widget> _body(CallView s) {
    if (widget.service.pilot && !s.paired) {
      return [
        Semantics(
            header: true,
            liveRegion: true,
            child: const VioletTitle('Falta un iPhone', white: true, size: 32)),
        _copy(
            'Escanea el QR del $name con el otro iPhone y pulsa «Emparejar este iPhone» en Safari. Mantén esta pestaña abierta.'),
        const SizedBox(height: 18),
        const LinearProgressIndicator(
            color: violet, backgroundColor: Colors.white12),
        const SizedBox(height: 18),
        _copy('La llamada solo empezará cuando ambos aceptéis y entréis.'),
      ];
    }
    final mine = s.proposer == widget.uid;
    final ready = s.ready.contains(widget.uid);
    final canJoin = s.at <= now;
    final what = '${s.video ? 'Videollamada' : 'Voz'} · ${callWhen(s.at, now)}';
    final incoming = s.phase == 'offered' && !mine;
    return [
      Semantics(
          header: true,
          liveRegion: true,
          child: VioletTitle(
              switch (s.phase) {
                'offered' => mine ? 'Propuesta enviada' : 'Te propone hablar',
                'accepted' => ready ? 'Esperando a $name' : 'Llamada acordada',
                'decision' =>
                  s.voted ? 'Decisión guardada' : '¿Quieres repetir?',
                'continued' => 'Queréis repetir',
                'closed' => 'Conexión cerrada',
                'active' => stopped ? 'Llamada detenida' : 'Llamada en curso',
                _ => 'Tres minutos'
              },
              white: true,
              size: 33)),
      if (widget.service.pilot && s.phase == 'idle') ...[
        Semantics(
            liveRegion: true,
            child: _copy(
                'iPhone ${widget.uid} y $name emparejados. Elige la modalidad en un solo iPhone y acepta la propuesta en el otro.')),
        if (s.until > now)
          Text(
              'Acceso hasta las ${TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(s.until)).format(context)}',
              style:
                  const TextStyle(color: violet, fontWeight: FontWeight.w700)),
      ] else if (s.phase == 'idle')
        _copy(
            'Elige cómo y cuándo hablar. Solo entraréis si ambos aceptáis. Podéis ampliar el tiempo de mutuo acuerdo.'),
      if (s.phase == 'continued')
        _copy(
            'Los dos queréis volver a hablar. Podéis acordar otra llamada cuando os apetezca.'),
      if (s.phase == 'offered' || s.phase == 'accepted') ...[
        _summary('$what · 3 min', s.video),
        if (incoming) ...[
          _primary('Aceptar propuesta', 'accept', Icons.check),
          _link('Rechazar', 'decline'),
          const Divider(color: Colors.white24),
          _copy('¿Prefieres otra opción?')
        ] else if (s.phase == 'offered') ...[
          _copy('$name tiene que aceptar antes de que podáis entrar.'),
          if (local)
            _demo([
              _link('Aceptar', 'accept', peer: true),
              _link('Rechazar', 'decline', peer: true)
            ]),
          _link('Retirar propuesta', 'cancel')
        ] else ...[
          _copy(ready
              ? 'Tu confirmación dura 90 segundos. La llamada empezará cuando ambos estéis dentro.'
              : canJoin
                  ? 'Cuando los dos entréis empezarán los tres minutos.'
                  : 'Podréis entrar a la hora acordada, durante diez minutos.'),
          if (canJoin && !ready && !local)
            _copy(s.video
                ? 'Al entrar, permite usar el micrófono y la cámara.'
                : 'Al entrar, permite usar el micrófono. La cámara permanecerá apagada.'),
          if (canJoin && !ready)
            _primary('Entrar en la llamada', 'join',
                s.video ? Icons.videocam : Icons.call),
          if (local && !canJoin) _link('Simular la hora acordada', 'advance'),
          if (local && ready) _demo([_link('Entrar', 'join', peer: true)]),
          _link('Cancelar llamada', 'cancel')
        ]
      ],
      if (s.canPropose && (!mine || s.phase != 'offered')) ...[
        const SizedBox(height: 8),
        _choicePair(
            'Tipo de llamada',
            _choice('Voz', Icons.call_outlined, !video,
                () => setState(() => video = false)),
            _choice('Vídeo', Icons.videocam_outlined, video,
                () => setState(() => video = true))),
        const SizedBox(height: 10),
        _choicePair(
            'Cuándo hablar',
            _choice('Ahora', Icons.schedule, slot == null,
                () => setState(() => slot = null)),
            _choice(
                slot == null
                    ? 'Otra hora'
                    : callWhen(slot!.millisecondsSinceEpoch, now),
                Icons.calendar_today_outlined,
                slot != null,
                _pick)),
        _primary(incoming ? 'Proponer cambio' : 'Enviar propuesta', 'propose',
            video ? Icons.videocam : Icons.call),
      ],
      if (s.phase == 'decision') ...[
        _copy(s.voted
            ? 'Tu respuesta es privada. Esperamos a que la otra persona decida.'
            : 'Solo podréis volver a llamaros si ambos elegís continuar. Tu respuesta es privada.'),
        if (!s.voted) ...[
          _primary('Quiero repetir', 'voteYes', Icons.favorite),
          _link('Prefiero dejarlo aquí', 'voteNo'),
        ] else if (local)
          _demo([
            _link('Repetir', 'voteYes', peer: true),
            _link('Cerrar', 'voteNo', peer: true)
          ])
      ],
      if (s.phase == 'closed') ...[
        _copy('Esta conexión ha terminado. Ya no podéis llamaros.'),
        const SizedBox(height: 12),
        FilledButton(
            onPressed: _close,
            style: violetButton(),
            child: const Text('Volver a Attra', textAlign: TextAlign.center)),
      ],
      if (s.phase == 'active' && !stopped && !inRoom) ...[
        _copy(s.video
            ? 'Al volver, podrás usar tu cámara y el micrófono.'
            : 'Al volver, podrás usar el micrófono.'),
        FilledButton.icon(
            style: violetButton(),
            onPressed: () => setState(() => joinedVersion = s.version),
            icon: Icon(s.video ? Icons.videocam : Icons.call),
            label: Text(s.video ? 'Volver con vídeo' : 'Volver con voz')),
        _link('Colgar', 'leave'),
      ],
      if (s.phase == 'active' && stopped)
        _primary('Confirmar fin', 'leave', Icons.call_end),
      if (!['closed', 'decision'].contains(s.phase)) ...[
        const SizedBox(height: 14),
        const Text('Sin compartir el teléfono · Sin grabación',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 13))
      ],
      if (local)
        const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Prueba local · Sin acceso a cámara ni micrófono',
                textAlign: TextAlign.center,
                style: TextStyle(color: violet, fontSize: 12))),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = state;
    final displayRoom = s != null && inRoom && s.endsAt > now;
    final waiting =
        s != null && s.phase == 'accepted' && s.ready.contains(widget.uid);
    return PopScope(
        canPop: !displayRoom && !waiting && !busy,
        onPopInvokedWithResult: (pop, result) {
          if (!pop && (displayRoom || waiting)) _close();
        },
        child: Scaffold(
            backgroundColor: night,
            body: displayRoom
                ? CallRoom(
                    key: ValueKey(s.version),
                    name: name,
                    photoUrl: widget.other.photoUrl,
                    video: s.video,
                    local: local,
                    remaining: ((s.endsAt - now) / 1000).ceil(),
                    credentials: () =>
                        widget.service.credentials(widget.id, s.version),
                    extensionRequested: s.extensions.contains(widget.uid),
                    peerWantsExtension: s.extensions.contains(widget.other.uid),
                    onExtend: () => _send('extend'),
                    onDemoPeerExtend: () => _send('extend', peer: true),
                    onLeave: () => _send('leave'),
                    onSafety: _safety)
                : CustomScrollView(controller: scroll, slivers: [
                    SliverAppBar(
                      automaticallyImplyLeading: false,
                      pinned: true,
                      systemOverlayStyle: SystemUiOverlayStyle.light,
                      toolbarHeight: 62,
                      leadingWidth: 80,
                      leading: Center(
                          child: VioletCircle(Icons.arrow_back_ios_new,
                              'Volver', busy ? null : _close)),
                      actions: [
                        Padding(
                            padding: const EdgeInsets.only(right: 16),
                            child: VioletCircle(
                                Icons.shield_outlined, 'Seguridad', _safety))
                      ],
                      backgroundColor: night,
                      expandedHeight: (MediaQuery.sizeOf(context).height * .41 -
                              MediaQuery.paddingOf(context).top)
                          .clamp(170, 390)
                          .toDouble(),
                      flexibleSpace: FlexibleSpaceBar(
                        collapseMode: CollapseMode.parallax,
                        background: Stack(fit: StackFit.expand, children: [
                          if (widget.service.pilot) ...[
                            const DecoratedBox(
                                decoration: BoxDecoration(
                                    gradient: RadialGradient(
                                        center: Alignment(0, -.05),
                                        radius: .64,
                                        colors: [
                                  Color(0xFF45376E),
                                  Color(0xFF201D36),
                                  night
                                ]))),
                            Align(
                                alignment: const Alignment(0, -.06),
                                child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.phone_iphone_rounded,
                                              size: 60, color: Colors.white),
                                          Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 14),
                                              child: Icon(
                                                  s?.paired == true
                                                      ? Icons.favorite_rounded
                                                      : Icons
                                                          .more_horiz_rounded,
                                                  color: violet,
                                                  size: 37)),
                                          Icon(Icons.phone_iphone_rounded,
                                              size: 60,
                                              color: s?.paired == true
                                                  ? Colors.white
                                                  : Colors.white38),
                                        ]))),
                          ] else
                            VioletPhoto(widget.other.photoUrl, name),
                          Positioned(
                              bottom: 21,
                              left: 22,
                              right: 20,
                              child: VioletName(
                                  widget.service.pilot && s?.paired != true
                                      ? 'Tu iPhone ${widget.uid}'
                                      : name,
                                  widget.other.age,
                                  verified: widget.other.verified)),
                        ]),
                      ),
                    ),
                    SliverToBoxAdapter(
                        child: Center(
                            child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 584),
                                child: Padding(
                                    padding: EdgeInsets.fromLTRB(
                                        21,
                                        12,
                                        21,
                                        24 +
                                            MediaQuery.paddingOf(context)
                                                .bottom),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          if (issue != null) ...[
                                            _copy(issue!),
                                            if (denied)
                                              TextButton(
                                                  style: TextButton.styleFrom(
                                                      foregroundColor: violet,
                                                      minimumSize:
                                                          const Size(48, 48)),
                                                  onPressed: Geolocator
                                                      .openAppSettings,
                                                  child: const Text(
                                                      'Abrir Ajustes'))
                                            else
                                              _link('Actualizar', 'read')
                                          ],
                                          if (s != null) ..._body(s),
                                          if (s == null && issue == null)
                                            const Center(
                                                child:
                                                    CircularProgressIndicator(
                                                        color: violet))
                                        ]))))),
                  ])));
  }
}
