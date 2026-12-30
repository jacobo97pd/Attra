import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import '../../widgets/attra_violet.dart';
import '../match/data/match_service.dart';
import '../match/domain/user_match.dart';
import '../profile/domain/profile_summary.dart';
import '../profile/data/profile_summary_repository.dart';
import 'call_service.dart';
import 'call_panel.dart';

Future<void> showLaunchInfo(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (c) => SafeArea(
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const VioletTitle('Attra es gratis', size: 32),
                  const SizedBox(height: 14),
                  const Text('Aquí no coleccionas matches. Conoces personas.',
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 14),
                  const Text(
                      'Descubrir, hacer match, verificar tu perfil y hablar por voz o vídeo son gratis. Tu teléfono se queda contigo.',
                      style: TextStyle(fontSize: 17)),
                  const SizedBox(height: 16),
                  const Text(
                      'En el futuro podría haber un plan Premium con más búsquedas con IA, filtros, visibilidad y Super Likes. El pago nunca aumentará vuestra afinidad.',
                      style: TextStyle(fontSize: 16)),
                  const SizedBox(height: 20),
                  FilledButton(
                      style: violetButton(),
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Entendido'))
                ]))));

class CallsInbox extends StatefulWidget {
  const CallsInbox(
      {super.key,
      required this.uid,
      required this.service,
      required this.matches,
      required this.summaries,
      this.discover});
  final String uid;
  final CallService service;
  final MatchService matches;
  final ProfileSummaryRepository summaries;
  final VoidCallback? discover;
  @override
  State<CallsInbox> createState() => _InboxState();
}

class _InboxState extends State<CallsInbox> {
  late final stream = widget.matches.observeMatches(widget.uid);
  final profiles = <String, Future<ProfileSummary>>{};
  Map<String, CallView> states = {};
  Timer? timer;
  bool loading = false, error = false, inactive = false;
  @override
  void initState() {
    super.initState();
    _refresh();
    timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted &&
          TickerMode.valuesOf(context).enabled &&
          ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _refresh();
      }
    });
  }

  Future<void> _refresh() async {
    if (loading) return;
    loading = true;
    try {
      final r = await widget.service.inbox();
      if (mounted) {
        setState(() {
          states = r;
          error = inactive = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = true;
          inactive = e is FirebaseFunctionsException &&
              const {'not-found', 'unimplemented'}.contains(e.code);
        });
      }
    } finally {
      loading = false;
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  String label(CallView? s) {
    if (s == null) return 'Proponer llamada';
    final when = callWhen(s.at, s.now);
    final type = s.video ? 'Videollamada' : 'Voz';
    return switch (s.phase) {
      'offered' || 'accepted' => '$type · $when',
      'active' => '$type en curso',
      'decision' => s.voted ? 'Esperando decisión' : '¿Quieres repetir?',
      'continued' => 'Queréis repetir',
      'closed' => 'Conexión cerrada',
      _ => 'Proponer llamada',
    };
  }

  /// La etiqueta superior explica el estado. La inferior reserva la hora
  /// acordada, también cuando la propuesta se ha enviado desde este móvil.
  Widget? _badge(CallView? s) {
    final status = switch (s?.phase) {
      'offered' when s?.proposer == widget.uid => (
          Icons.schedule_rounded,
          'Esperando respuesta',
          false
        ),
      'offered' => (Icons.call_received_rounded, 'Por responder', true),
      'accepted' => (Icons.event_available_outlined, 'Confirmada', false),
      'active' => (Icons.graphic_eq_rounded, 'En directo', true),
      'decision' when s?.voted == false => (
          Icons.favorite_border_rounded,
          'Tu decisión',
          true
        ),
      _ => null
    };
    if (status == null) return null;
    final ink = status.$3 ? night : Colors.white;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        color: status.$3 ? violet : const Color(0xc0181722),
        border:
            Border.all(color: status.$3 ? Colors.transparent : Colors.white24),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(status.$1, color: ink, size: 17),
        const SizedBox(width: 6),
        Flexible(
            child: Text(status.$2,
                style: TextStyle(
                    color: ink, fontSize: 14, fontWeight: FontWeight.w700))),
      ]),
    );
  }

  /// La fase de cada match determina el gesto disponible. Una conexión
  /// terminada nunca debe insinuar que se puede volver a llamar.
  IconData _actionIcon(CallView? state) => switch (state?.phase) {
        'closed' => Icons.lock_outline_rounded,
        'decision' when state?.voted == true => Icons.hourglass_bottom_rounded,
        'decision' => Icons.favorite_border_rounded,
        'offered' when state?.proposer == widget.uid =>
          Icons.more_horiz_rounded,
        'offered' => Icons.arrow_forward_rounded,
        'accepted' when (state?.at ?? 0) > (state?.now ?? 0) =>
          Icons.calendar_today_rounded,
        _ => state?.video == true ? Icons.videocam_rounded : Icons.call_rounded,
      };

  int priority(UserMatch m) {
    final s = states[m.id];
    if (s == null) return 4;
    return switch (s.phase) {
      'active' => 0,
      'accepted' => 1,
      'offered' when s.proposer != widget.uid => 2,
      'decision' || 'continued' => 3,
      'closed' => 6,
      _ => 5
    };
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<UserMatch>>(
      stream: stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return const Center(
              child: Text('No se pudieron cargar tus matches.'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = snap.requireData
            .where((m) => m.status.isActive && m.users.contains(widget.uid))
            .toList()
          ..sort((a, b) => priority(a).compareTo(priority(b)));
        return Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 608),
                child: RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
                        itemCount: items.length + 1,
                        itemBuilder: (context, i) {
                          if (i == 0) {
                            return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (items.isEmpty) ...[
                                    const Text(
                                        'Aquí no coleccionas matches. Conoces personas.',
                                        style: TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w800,
                                            height: 1.18,
                                            letterSpacing: -.6)),
                                    const SizedBox(height: 12),
                                  ],
                                  Text('Voz o vídeo · 3 minutos para empezar',
                                      style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700)),
                                  if (widget.service.local)
                                    Padding(
                                        padding: const EdgeInsets.only(top: 5),
                                        child: Text(
                                            'Simulación local · Sin cámara ni micrófono',
                                            style: TextStyle(
                                                fontSize: 14,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant))),
                                  const SizedBox(height: 18),
                                  if (inactive)
                                    const Text(
                                        'Las llamadas aún no están activadas en esta versión de prueba.',
                                        style: TextStyle(fontSize: 15))
                                  else if (error)
                                    TextButton.icon(
                                        onPressed: _refresh,
                                        icon: const Icon(Icons.sync),
                                        label: const Text(
                                            'No se actualizaron las llamadas. Reintentar')),
                                  if (items.isEmpty) ...[
                                    const SizedBox(height: 64),
                                    const Icon(Icons.call_outlined,
                                        size: 50, color: violet),
                                    const SizedBox(height: 20),
                                    const Text(
                                        'Tu primer match aparecerá aquí. Elegid una hora y entrad cuando ambos estéis listos.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(fontSize: 17)),
                                    const SizedBox(height: 22),
                                    if (widget.discover != null)
                                      FilledButton(
                                          style: violetButton(),
                                          onPressed: widget.discover,
                                          child:
                                              const Text('Descubrir perfiles'))
                                  ]
                                ]);
                          }
                          final match = items[i - 1];
                          final otherId = match.otherUid(widget.uid);
                          final s = states[match.id];
                          return FutureBuilder<ProfileSummary>(
                              key: ValueKey(match.id),
                              future: profiles.putIfAbsent(otherId,
                                  () => widget.summaries.fetch(otherId)),
                              initialData: widget.summaries.peek(otherId),
                              builder: (c, p) {
                                final other = p.data;
                                if (other == null) {
                                  return ListTile(
                                      title: Text(p.hasError
                                          ? 'No se pudo cargar el perfil'
                                          : 'Cargando perfil…'),
                                      onTap: () => setState(
                                          () => profiles.remove(otherId)));
                                }
                                final badge = _badge(s);
                                final closed = s?.phase == 'closed';
                                final primary = i == 1 && !closed;
                                return Padding(
                                    padding: const EdgeInsets.only(bottom: 13),
                                    child: Material(
                                        color: night,
                                        borderRadius: BorderRadius.circular(25),
                                        clipBehavior: Clip.antiAlias,
                                        child: InkWell(
                                          onTap: () async {
                                            await Navigator.of(context).push(
                                                MaterialPageRoute<void>(
                                                    builder: (_) => CallPanel(
                                                        id: match.id,
                                                        uid: widget.uid,
                                                        other: other,
                                                        service: widget.service,
                                                        matches:
                                                            widget.matches)));
                                            if (mounted) _refresh();
                                          },
                                          child: Stack(children: [
                                            Positioned.fill(
                                                child: VioletPhoto(
                                                    other.photoUrl,
                                                    other.displayName)),
                                            const Positioned.fill(
                                                child: DecoratedBox(
                                                    decoration: BoxDecoration(
                                                        gradient: LinearGradient(
                                                            begin: Alignment
                                                                .topCenter,
                                                            end: Alignment
                                                                .bottomCenter,
                                                            colors: [
                                                  Colors.transparent,
                                                  Color(0xe0080710)
                                                ],
                                                            stops: [
                                                  .35,
                                                  1
                                                ])))),
                                            Padding(
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                        15, 15, 15, 17),
                                                child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      if (badge != null) badge,
                                                      SizedBox(
                                                          height: primary
                                                              ? 132
                                                              : (badge == null
                                                                  ? 85
                                                                  : 62)),
                                                      Row(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .end,
                                                          children: [
                                                            Expanded(
                                                                child: Column(
                                                                    crossAxisAlignment:
                                                                        CrossAxisAlignment
                                                                            .start,
                                                                    children: [
                                                                  VioletName(
                                                                      other
                                                                          .displayName,
                                                                      other.age,
                                                                      verified:
                                                                          other
                                                                              .verified),
                                                                  const SizedBox(
                                                                      height:
                                                                          3),
                                                                  Text(label(s),
                                                                      style: const TextStyle(
                                                                          color: Colors
                                                                              .white,
                                                                          fontSize:
                                                                              16,
                                                                          fontWeight: FontWeight
                                                                              .w500,
                                                                          height:
                                                                              1.24)),
                                                                ])),
                                                            const SizedBox(
                                                                width: 8),
                                                            CircleAvatar(
                                                                radius: 25,
                                                                backgroundColor:
                                                                    closed
                                                                        ? Colors
                                                                            .white12
                                                                        : violet,
                                                                foregroundColor:
                                                                    closed
                                                                        ? Colors
                                                                            .white70
                                                                        : night,
                                                                child: Icon(
                                                                    _actionIcon(
                                                                        s))),
                                                          ]),
                                                    ])),
                                          ]),
                                        )));
                              });
                        }))));
      });
}
