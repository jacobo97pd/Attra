import '../../../widgets/attra_violet.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../../../core/config/app_store_validation_config.dart';
import '../../../theme/app_spacing.dart';
import '../../../widgets/attra_attraction.dart';
import '../../../widgets/attra_editorial.dart';
import '../../../widgets/attra_image.dart';
import '../../../widgets/attra_loader.dart';
import '../../../widgets/attra_mercury.dart';
import '../../../widgets/attra_motion.dart';

import '../../chat_game/domain/chat_game.dart';
import '../../connection_lab/presentation/anti_ghosting_coach_screen.dart';
import '../../connection_lab/presentation/conversation_games_screen.dart';
import '../../connection_lab/presentation/demo_challenge_screen.dart';
import '../../date_plans/data/date_plan_service.dart';
import '../../date_plans/presentation/date_plan_proposal_sheet.dart';
import '../../date_plans/presentation/date_plans_strip.dart';
import '../../date_plans/presentation/plan_preferences_sheet.dart';
import '../../match/data/match_service.dart';
import '../../profile/domain/profile_state.dart';
import '../../profile/domain/profile_summary.dart';
import '../../profile/presentation/profile_view_screen.dart';
import '../../feed/data/feed_metrics_service.dart';
import '../../match/domain/date_builder.dart';
import '../../match/domain/match_journey.dart';
import '../../match/domain/user_match.dart';
import '../../match/presentation/date_builder_sheet.dart';
import '../../match/presentation/icebreaker_sheet.dart';
import '../../match/presentation/match_journey_card.dart';
import '../../anti_ghosting/data/anti_ghosting_analytics.dart';
import '../../anti_ghosting/domain/conversation_turn.dart';
import '../../anti_ghosting/domain/nudge_tier.dart';
import '../../anti_ghosting/presentation/anti_ghosting_nudge_card.dart';
import '../../anti_ghosting/presentation/close_conversation_sheet.dart';
import '../../anti_ghosting/presentation/date_follow_up_sheet.dart';
import '../../safedate/data/safedate_service.dart';
import '../../safedate/presentation/create_plan_sheet.dart';
import '../../safedate/presentation/safety_check_sheet.dart';
import '../../safety/presentation/safety_actions.dart';
import '../../spark/data/spark_service.dart';
import '../../spark/presentation/spark_entry_card.dart';
import '../../spark/presentation/spark_game_screen.dart';
import '../../../security/screen_guard.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/attra_colors.dart';
import '../data/chat_service.dart';
import '../domain/chat.dart';
import '../data/reply_suggestion_service.dart';
import '../domain/chat_message.dart';
import '../domain/reply_suggestion_policy.dart';
import 'date_proposal_sheet.dart';
import 'voice_note_bubble.dart';
import '../../../widgets/attra_alive.dart';

/// Pantalla de conversacion: cabecera con el otro perfil, lista de mensajes
/// (incluida la card de contexto si el match nacio de un comentario a foto),
/// input de texto y menu (ver perfil/silenciar/unmatch/bloquear/reportar).
class ChatDetailScreen extends StatefulWidget {
  // El laboratorio de ejemplos se activa solo en compilaciones de prueba.
  static const bool showExamples = bool.fromEnvironment('ATTRA_CHAT_LAB');
  final bool voiceHint;
  final String? initialDraft;
  const ChatDetailScreen({
    this.voiceHint = false,
    this.initialDraft,
    super.key,
    required this.chatId,
    required this.currentUid,
    required this.other,
    required this.chatService,
    required this.matchService,
    this.loadProfile,
    this.sparkService,
    this.sparkEnabled = false,
    this.metrics,
    this.journeyEnabled = false,
    this.icebreakersEnabled = false,
    this.dateBuilderEnabled = false,
    this.dateBuilderFull = false,
    this.thisOrThatEnabled = false,
    this.doubleAnswerEnabled = false,
    this.twoTruthsEnabled = false,
    this.matchReactivationEnabled = false,
    this.chatGameEnabled = false,
    this.closeGracefullyEnabled = false,
    this.nudgesEnabled = false,
    this.replySuggestionService,
    this.replySuggestionsEnabled = false,
    this.onRequestSuggestionConsent,
    this.dateFollowupEnabled = false,
    this.datePlansEnabled = false,
    this.datePlanService,
    this.safeDateService,
    this.safeDatePlanEnabled = false,
    this.safeDateAiRiskEnabled = false,
    this.safeDateSafePlacesEnabled = false,
    this.onOpenUpgrade,
  });

  /// Abre el paywall cuando el backend rechaza un minijuego por el límite
  /// diario del plan. Opcional: si no llega, el aviso explica el límite igual.
  final VoidCallback? onOpenUpgrade;

  final String chatId;
  final String currentUid;
  final ProfileSummary other;
  final ChatService chatService;
  final MatchService matchService;

  /// Carga el perfil del otro usuario para verlo al pinchar la cabecera.
  final Future<SeedProfile?> Function(String uid)? loadProfile;

  /// Attra Spark (opcional). Si `sparkEnabled` es true y hay servicio, se
  /// muestra la card de Spark sobre el chat. Si no, el chat va igual que siempre.
  final SparkService? sparkService;
  final bool sparkEnabled;

  /// Telemetría del embudo (opcional; null = no registra). messageSent,
  /// conversationStarted (primer mensaje), dateProposed.
  final FeedMetricsService? metrics;

  /// Match Journey (Fase 8): card de recorrido guiado sobre el chat. Opt-in por
  /// flag; si off, el chat va igual que siempre.
  final bool journeyEnabled;
  final bool icebreakersEnabled;
  final bool dateBuilderEnabled;
  final bool dateBuilderFull;
  final bool thisOrThatEnabled;
  final bool doubleAnswerEnabled;
  final bool twoTruthsEnabled;
  final bool matchReactivationEnabled;

  /// "Duelo de Química" (reto de 5 min con resultado IA). Opt-in por flag.
  final bool chatGameEnabled;

  /// Attra Clear §3: muestra "Cerrar conversación" en el menú del chat.
  final bool closeGracefullyEnabled;

  /// Attra Clear §5: muestra nudges in-chat cuando llevas tiempo sin responder.
  final bool nudgesEnabled;

  /// Sugerencias de respuesta (Pro + consentimiento). Nulo = función apagada.
  final ReplySuggestionService? replySuggestionService;

  /// Ya comprobado arriba: plan Pro vigente, consentimiento dado y flag remoto.
  /// Aquí solo se decide CUÁNDO enseñarlas, no si se tiene derecho.
  final bool replySuggestionsEnabled;

  /// Se llama cuando alguien con Pro las pide sin haber dado consentimiento.
  final VoidCallback? onRequestSuggestionConsent;

  /// Attra Clear §6: muestra el follow-up "¿Cómo fue la cita?" tras una cita.
  final bool dateFollowupEnabled;

  /// Attra Plans: propuestas de cita con opciones + votación. Opt-in por flag;
  /// requiere `datePlanService`. Si off/null, el chat va igual que siempre.
  final bool datePlansEnabled;
  final DatePlanService? datePlanService;

  /// Attra SafeDate: "Planear cita segura" en el menú del chat. Opt-in por flag
  /// (`feature_safedate_date_plan_enabled`) + servicio. Si off/null, no aparece.
  final SafeDateService? safeDateService;
  final bool safeDatePlanEnabled;

  /// Attra SafeDate Fase 6: "Revisar seguridad" en el menú del chat. Opt-in por
  /// flag (`feature_safedate_ai_risk_detection_enabled`) + servicio.
  final bool safeDateAiRiskEnabled;

  /// Attra SafeDate Fase 7: permite elegir un lugar recomendado al planear.
  final bool safeDateSafePlacesEnabled;

  @override
  State<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends State<ChatDetailScreen> {
  static const int _maxRecordSeconds = 90;

  final TextEditingController _input = TextEditingController();
  List<String> _suggestions = const <String>[];
  bool _loadingSuggestions = false;
  DateTime? _lastSuggestedAt;
  final FocusNode _inputFocus = FocusNode();
  final ImagePicker _picker = ImagePicker();
  final AudioRecorder _recorder = AudioRecorder();
  final VoiceNotePlayerController _voicePlayer = VoiceNotePlayerController();
  int _historyLimit = 100;
  final _mediaUrls = <String, (DateTime, Future<String>)>{};
  Future<String> _mediaUrl(String id) {
    final cached = _mediaUrls[id];
    final now = DateTime.now();
    if (cached != null && now.isBefore(cached.$1)) return cached.$2;
    final url = widget.chatService.attachment(widget.chatId, id);
    _mediaUrls[id] = (now.add(const Duration(minutes: 4)), url);
    return url;
  }

  late Stream<List<ChatMessage>> _messageStream =
      widget.chatService.observeMessages(widget.chatId);

  Widget _privateMedia(ChatMessage m, bool mine) {
    final data = m.media!;
    return FutureBuilder<String>(
      future: _mediaUrl(m.id),
      builder: (context, snap) {
        if (snap.hasError) {
          return TextButton.icon(
              onPressed: () => setState(() {
                    _mediaUrls.remove(m.id);
                  }),
              icon: const Icon(Icons.refresh),
              label: const Text('Volver a cargar adjunto'));
        }
        if (!snap.hasData) {
          return const SizedBox(
              height: 52, child: Center(child: AttraWaiting()));
        }
        final resolved = MediaInfo(
            storagePath: data.storagePath,
            downloadUrl: snap.data!,
            mimeType: data.mimeType,
            durationMs: data.durationMs,
            sizeBytes: data.sizeBytes,
            width: data.width,
            height: data.height,
            fileName: data.fileName);
        if (m.type.isVoiceNote) {
          return VoiceNoteBubble(
              media: resolved, mine: mine, controller: _voicePlayer);
        }
        return _ImageBubble(
            media: resolved,
            mine: mine,
            heroTag: 'chat-photo-${widget.chatId}-${m.id}');
      },
    );
  }

  int _messagesAttempt = 0;

  bool _uploadingMedia = false;

  /// Qué se está enviando ahora mismo (foto, nota de voz…), para la franja de
  /// [AttraInlineLoader]. Sin esto decía siempre lo mismo o nada.
  String _uploadingLabel = 'Enviando…';
  bool _recording = false;

  /// Mensajes de texto salientes mostrados de forma OPTIMISTA: aparecen al
  /// instante (estado "enviando") y se reconcilian cuando el stream confirma su
  /// id real. Esto hace que el chat se sienta inmediato pese al round-trip de la
  /// Cloud Function.
  final List<_OutgoingMessage> _outgoing = <_OutgoingMessage>[];

  /// Nº de mensajes "reales" (texto/media/propuesta) ya en el chat — para
  /// detectar el PRIMER mensaje y registrar `conversationStarted` una vez.
  int _realMessageCount = 0;
  bool _conversationLogged = false;

  /// Últimos mensajes vistos por el stream (para analizar la conversación real
  /// desde el coach anti-ghosting, sin volver a leer de red).
  List<ChatMessage> _lastMessages = const <ChatMessage>[];

  /// Cuánto habéis hablado los DOS: un monólogo no acerca las gotas.
  final ValueNotifier<double> _bond = ValueNotifier<double>(0);

  void _measureBond(List<ChatMessage> messages) {
    final int mine = messages
        .where((ChatMessage m) => m.senderId == widget.currentUid)
        .length;
    final int theirs = messages
        .where((ChatMessage m) => m.senderId == widget.other.uid)
        .length;
    final double bond = (math.min(mine, theirs) / 6).clamp(0.0, 1.0);
    if (bond == _bond.value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _bond.value = bond;
    });
  }

  /// Journey derivado del chat (Fase 8) + si el usuario ocultó la card.
  MatchJourney? _journey;
  bool _journeyDismissed = false;

  /// Attra Clear §5: nudge in-chat. Se oculta esta sesión al pulsar "luego" y se
  /// registra "shown" una sola vez por nivel.
  bool _nudgeDismissed = false;
  String? _nudgeShownKey;

  /// Attra Clear §6: follow-up post-cita, ocultable esta sesión.
  bool _followUpDismissed = false;

  /// Sugerencia de Attra Spark ocultada esta sesión.
  bool _sparkDismissed = false;

  /// Último estado del chat que ha traído el stream del cuerpo. Decide si la
  /// cabecera deja abrir el perfil del otro: tras un bloqueo, quien fue
  /// bloqueado seguía pudiendo ver el perfil completo de quien le bloqueó.
  Chat? _chat;
  bool _chatLoaded = false;

  /// Sin chat cargado todavía se deja el gesto (se comprueba al tocar, ver
  /// [_openProfile]) para no hacer parpadear la cabecera en cada apertura.
  bool get _canOpenProfile =>
      widget.loadProfile != null &&
      (!_chatLoaded || (_chat?.allowsProfileAccess ?? false));

  /// Guarda el estado que trae el stream del cuerpo. La cabecera vive fuera de
  /// ese StreamBuilder, así que si cambia el permiso se repinta en el frame
  /// siguiente (no se puede llamar a setState en mitad de un build).
  void _trackChat(AsyncSnapshot<Chat?> snap) {
    final bool loaded = snap.hasData ||
        snap.connectionState == ConnectionState.active ||
        snap.connectionState == ConnectionState.done;
    if (!loaded) return;
    final bool before = _canOpenProfile;
    _chat = snap.data;
    _chatLoaded = true;
    if (before != _canOpenProfile) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
  }

  AntiGhostingAnalytics get _antiGhostingAnalytics =>
      AntiGhostingAnalytics(uid: widget.currentUid, metrics: widget.metrics);

  Duration _recordElapsed = Duration.zero;
  Timer? _recordTimer;

  /// Path absoluto donde `record` guarda la nota de voz (fallback si stop() no
  /// lo devuelve). Vacío en web.
  String _recordPath = '';

  // Duelo de Química activo: para etiquetar mensajes con su sesión y cerrar el
  // reto cuando vence el tiempo (lo dispara el cliente; el backend es idempotente).
  String? _activeGameSessionId;
  DateTime? _activeGameEndsAt;
  bool _finishingGame = false;

  /// Qué fallaba: la suscripción a la sesión y el temporizador de cierre vivían
  /// DENTRO de la burbuja del reto. Como la lista de mensajes es perezosa, al
  /// hacer scroll la burbuja se destruía, el temporizador moría con ella y
  /// `finishChatGame` no se llamaba nunca: el veredicto de la IA no llegaba y la
  /// sesión se quedaba colgada en "active" hasta que alguien volviera a verla.
  /// Ahora la sesión se observa desde la pantalla, que sobrevive al scroll.
  String? _trackedGameSessionId;
  StreamSubscription<ChatGameSession?>? _gameSub;
  Timer? _gameTicker;

  /// Empieza a vigilar la sesión de duelo más reciente del chat (idempotente).
  void _trackGameSession(String? sessionId) {
    if (sessionId == _trackedGameSessionId) return;
    _trackedGameSessionId = sessionId;
    _gameSub?.cancel();
    _gameSub = null;
    if (sessionId == null || sessionId.isEmpty) {
      _gameTicker?.cancel();
      _gameTicker = null;
      _onGameActive(null, null);
      return;
    }
    _gameSub = widget.chatService
        .observeGameSession(widget.chatId, sessionId)
        .listen(_onTrackedSession);
  }

  final Set<String> _seenActive = {};
  final Set<String> _seenComplete = {};

  void _onTrackedSession(ChatGameSession? session) {
    if (!mounted) return;
    final bool active = session != null && session.status.isActive;
    if (session != null) {
      if (active && _seenActive.add(session.id)) {
        widget.metrics?.log(FeedMetricsService.gameStarted,
            uid: widget.currentUid, targetUid: widget.other.uid);
      }
      if (session.status.isCompleted &&
          _seenActive.contains(session.id) &&
          _seenComplete.add(session.id)) {
        widget.metrics?.log(FeedMetricsService.gameCompleted,
            uid: widget.currentUid, targetUid: widget.other.uid);
      }
    }
    _onGameActive(active ? session.id : null, active ? session.endsAt : null);
    if (active) {
      _gameTicker ??=
          Timer.periodic(const Duration(seconds: 1), (_) => _checkGameTimeUp());
      _checkGameTimeUp();
    } else {
      _gameTicker?.cancel();
      _gameTicker = null;
    }
  }

  /// Cierra el reto en cuanto vence el tiempo, esté o no visible la tarjeta.
  void _checkGameTimeUp() {
    final String? id = _activeGameSessionId;
    final DateTime? endsAt = _activeGameEndsAt;
    if (id == null || endsAt == null) return;
    if (DateTime.now().isBefore(endsAt)) return;
    _gameTicker?.cancel();
    _gameTicker = null;
    _finishGame(id);
  }

  /// Guarda la sesión activa (para etiquetar los mensajes de esos 5 minutos).
  void _onGameActive(String? sessionId, DateTime? endsAt) {
    if (_activeGameSessionId == sessionId && _activeGameEndsAt == endsAt) {
      return;
    }
    if (!mounted) {
      _activeGameSessionId = sessionId;
      _activeGameEndsAt = endsAt;
      return;
    }
    setState(() {
      _activeGameSessionId = sessionId;
      _activeGameEndsAt = endsAt;
    });
  }

  Future<void> _finishGame(String sessionId) async {
    if (_finishingGame) return;
    _finishingGame = true;
    try {
      await widget.chatService
          .finishChatGame(chatId: widget.chatId, sessionId: sessionId);
    } catch (_) {/* idempotente: reintenta el otro participante */} finally {
      _finishingGame = false;
    }
  }

  // Codec elegido para grabar (depende de soporte de plataforma/navegador).
  String _recordContentType = 'audio/mp4';
  String _recordExt = 'm4a';

  @override
  void initState() {
    super.initState();
    final draft = widget.initialDraft?.trim() ?? '';
    if (draft.isNotEmpty && _input.text.isEmpty) {
      _input.value = TextEditingValue(
          text: draft,
          selection: TextSelection.collapsed(offset: draft.length));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _inputFocus.requestFocus();
      });
    }
    if (widget.voiceHint) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _snack(
              'Pulsa el micrófono para grabar. Podrás cancelar antes de enviar.');
        }
      });
    }
    // Marca leidos al abrir (best-effort).
    widget.chatService.markAsRead(widget.chatId).catchError((_) {});
  }

  void _retryMessages() {
    setState(() {
      _messagesAttempt++;
      _messageStream = _historyLimit == 100
          ? widget.chatService.observeMessages(widget.chatId)
          : widget.chatService.history(widget.chatId, _historyLimit);
    });
  }

  @override
  void dispose() {
    _bond.dispose();
    _recordTimer?.cancel();
    _gameTicker?.cancel();
    _gameSub?.cancel();
    _recorder.dispose();
    _voicePlayer.dispose();
    _inputFocus.dispose();
    _input.dispose();
    super.dispose();
  }

  String get _uid => widget.currentUid;

  bool get _gamesAvailable =>
      widget.icebreakersEnabled ||
      widget.thisOrThatEnabled ||
      widget.doubleAnswerEnabled ||
      widget.twoTruthsEnabled ||
      widget.chatGameEnabled ||
      (widget.sparkEnabled && widget.sparkService != null);

  void _useSparkQuestion(String question) {
    _input.text = question;
    _input.selection =
        TextSelection.fromPosition(TextPosition(offset: _input.text.length));
    Future<void>.delayed(const Duration(milliseconds: 250), () {
      if (mounted) _inputFocus.requestFocus();
    });
  }

  // --- Foto -----------------------------------------------------------------

  Future<void> _pickAndSendImage(bool canSend, {bool bomb = false}) async {
    if (!canSend) {
      _snack('Este chat ya no está disponible.');
      return;
    }
    final XFile? file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 2400,
      imageQuality: 90,
    );
    if (file == null || !mounted) return;
    final Uint8List bytes = await file.readAsBytes();
    if (!mounted) return;
    final bool confirmed = await _previewImage(bytes, bomb: bomb);
    if (!confirmed || !mounted) return;

    setState(() {
      _uploadingMedia = true;
      _uploadingLabel = bomb ? 'Enviando foto bomba…' : 'Enviando foto…';
    });
    try {
      if (bomb) {
        await widget.chatService.sendBombImage(
          chatId: widget.chatId,
          senderUid: _uid,
          bytes: bytes,
          fileName: file.name,
        );
      } else {
        await widget.chatService.sendImage(
          chatId: widget.chatId,
          senderUid: _uid,
          bytes: bytes,
          fileName: file.name,
        );
      }
      _logMessageMetrics();
    } on ChatServiceException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack(bomb
          ? 'No se pudo enviar la foto bomba.'
          : 'No se pudo enviar la foto.');
    } finally {
      if (mounted) setState(() => _uploadingMedia = false);
    }
  }

  Future<bool> _previewImage(Uint8List bytes, {bool bomb = false}) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: bomb ? const Text('Enviar foto bomba') : null,
        contentPadding: const EdgeInsets.all(12),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(bytes, fit: BoxFit.contain),
            ),
            if (bomb) ...<Widget>[
              const SizedBox(height: 12),
              const Text(
                'Solo se podra abrir una vez. Al tocarla, quedara marcada como vista.',
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancelar')),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: Icon(bomb ? Icons.visibility_off_outlined : Icons.send),
            label: Text(bomb ? 'Enviar bomba' : 'Enviar'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  // --- Nota de voz ----------------------------------------------------------

  Future<void> _startRecording(bool canSend) async {
    if (!canSend) {
      _snack('Este chat ya no está disponible.');
      return;
    }
    final bool allowed = await _recorder.hasPermission();
    if (!allowed) {
      _snack('Necesitamos permiso de micrófono para grabar.');
      return;
    }

    // Elige el primer codec soportado por la plataforma/navegador. En web aacLc
    // (m4a) NO suele estar disponible; opus/webm sí. En móvil aacLc va bien.
    final List<(AudioEncoder, String, String)> candidates =
        <(AudioEncoder, String, String)>[
      (AudioEncoder.aacLc, 'audio/mp4', 'm4a'),
      (AudioEncoder.opus, 'audio/webm', 'webm'),
      (AudioEncoder.wav, 'audio/wav', 'wav'),
    ];
    AudioEncoder? encoder;
    for (final (AudioEncoder, String, String) c in candidates) {
      if (await _recorder.isEncoderSupported(c.$1)) {
        encoder = c.$1;
        _recordContentType = c.$2;
        _recordExt = c.$3;
        break;
      }
    }
    if (encoder == null) {
      _snack('Tu dispositivo no soporta la grabación de audio.');
      return;
    }

    try {
      // iOS/Android necesitan un path ABSOLUTO y escribible; un nombre relativo
      // provoca PathNotFoundException al leer el archivo. En web se deja vacío.
      String path = '';
      if (!kIsWeb) {
        final dir = await getTemporaryDirectory();
        path =
            '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.$_recordExt';
      }
      _recordPath = path;
      await _recorder.start(RecordConfig(encoder: encoder), path: path);
    } catch (e) {
      _snack('No se pudo iniciar la grabación.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _recording = true;
      _recordElapsed = Duration.zero;
    });
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      if (!mounted) return;
      setState(() => _recordElapsed += const Duration(seconds: 1));
      if (_recordElapsed.inSeconds >= _maxRecordSeconds) _stopAndSend();
    });
  }

  Future<void> _cancelRecording() async {
    _recordTimer?.cancel();
    try {
      await _recorder.stop();
    } catch (_) {}
    if (mounted) setState(() => _recording = false);
  }

  Future<void> _stopAndSend() async {
    _recordTimer?.cancel();
    final int durationMs = _recordElapsed.inMilliseconds;
    String? path;
    try {
      path = await _recorder.stop();
    } catch (_) {}
    // En iOS, stop() puede devolver un path relativo o null; usamos el absoluto
    // que fijamos al empezar como respaldo.
    if ((path == null || path.isEmpty) && _recordPath.isNotEmpty) {
      path = _recordPath;
    }
    if (!mounted) return;
    setState(() => _recording = false);
    if (path == null || path.isEmpty || durationMs < 800) {
      if (durationMs < 800) _snack('Nota de voz demasiado corta.');
      return;
    }

    setState(() {
      _uploadingMedia = true;
      _uploadingLabel = 'Enviando nota de voz…';
    });
    try {
      final Uint8List bytes = await XFile(path).readAsBytes();
      await widget.chatService.sendVoiceNote(
        chatId: widget.chatId,
        senderUid: _uid,
        bytes: bytes,
        durationMs: durationMs,
        contentType: _recordContentType,
        extension: _recordExt,
      );
      _logMessageMetrics();
    } on ChatServiceException catch (e) {
      _snack(e.message);
    } catch (e) {
      _snack('No se pudo enviar la nota de voz: $e');
    } finally {
      if (mounted) setState(() => _uploadingMedia = false);
    }
  }

  Future<void> _send(bool canSend) async {
    final String text = _input.text.trim();
    if (text.isEmpty || !canSend) return;
    _logMessageMetrics();
    // Optimista: pinta el mensaje YA y limpia el input (sin esperar al backend).
    final _OutgoingMessage out = _OutgoingMessage(text: text);
    setState(() {
      _outgoing.add(out);
      _input.clear();
    });
    await _deliver(out);
  }

  /// Deriva el Match Journey (Fase 8) de las señales del chat. PURO read-model:
  /// sin backend. Detecta propuesta de cita, juego completado (mensaje de
  /// sistema de Spark) y última actividad.
  MatchJourney _deriveJourney(
    List<ChatMessage> messages, {
    String? persistedStatus,
  }) {
    String? proposalStatus;
    bool hasSystemGame = false;
    DateTime? lastActivity;
    for (final ChatMessage m in messages) {
      if (m.type.isDateProposal && m.dateProposal != null) {
        proposalStatus = m.dateProposal!.status.wireName;
      }
      if (m.type == MessageType.system ||
          (m.doubleAnswer?.isRevealed ?? false) ||
          (m.twoTruths?.isRevealed ?? false)) {
        hasSystemGame = true;
      }
      final DateTime? c = m.createdAt;
      if (c != null && (lastActivity == null || c.isAfter(lastActivity))) {
        lastActivity = c;
      }
    }
    final MatchJourney derived = MatchJourney.derive(
      realMessageCount: _realMessageCount,
      hasCompletedGame: hasSystemGame,
      dateProposalStatus: proposalStatus,
      lastActivityAt: lastActivity,
    );
    return MatchJourney.fromMap(
      persistedStatus == null
          ? null
          : <String, dynamic>{'journeyStatus': persistedStatus},
      fallback: derived.status,
      coolingDown: derived.coolingDown,
    );
  }

  // --- CTAs del Journey ---

  void _openIcebreaker(bool canSend) {
    showIcebreakerSheet(
      context,
      onPrefill: (String starter) {
        _input.text = starter;
        _input.selection = TextSelection.fromPosition(
            TextPosition(offset: _input.text.length));
        _inputFocus.requestFocus();
      },
      onProposePlan: canSend ? () => _proposePlanFlow(canSend) : null,
      onSpark: (widget.sparkEnabled && widget.sparkService != null)
          ? _inviteSparkFromJourney
          : null,
      onDoubleAnswer: widget.doubleAnswerEnabled
          ? () => _startDoubleAnswerFlow(canSend)
          : null,
      onTwoTruths:
          widget.twoTruthsEnabled ? () => _startTwoTruthsFlow(canSend) : null,
      onChatGame: widget.chatGameEnabled
          ? () => _startChatGameFlow(canSend, mode: 'normal')
          : null,
      onCoffeeChallenge: widget.chatGameEnabled
          ? () => _startChatGameFlow(canSend, mode: 'coffee_challenge')
          : null,
      // El hub de juegos se quedó sin entradas al reordenar la navegación: el
      // menú de juegos del chat vuelve a ofrecerlo desde cualquier conversación.
      onOpenGamesHub: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const ConversationGamesScreen(),
        ),
      ),
      showQuickQuestion: widget.icebreakersEnabled,
      showThisOrThat: widget.thisOrThatEnabled,
    );
  }

  /// Inicia el "Duelo de Química". El Reto Café pide consentimiento explícito.
  Future<void> _startChatGameFlow(bool canSend, {required String mode}) async {
    if (!canSend) {
      _snack('Este chat ya no está disponible.');
      return;
    }
    if (mode == 'coffee_challenge') {
      final bool ok = await showDialog<bool>(
            context: context,
            builder: (BuildContext ctx) => AlertDialog(
              backgroundColor: context.colors.surface,
              title: const Text('Reto Café ☕'),
              content: const Text(
                'Si hay ganador, el que pierde invita al primer café. Si hay '
                'empate, a medias.\n\nEsto es solo una dinámica divertida. Nadie '
                'está obligado a pagar nada fuera de la app.',
              ),
              actions: <Widget>[
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancelar')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Acepto y reto')),
              ],
            ),
          ) ??
          false;
      if (!ok || !mounted) return;
    }
    try {
      await widget.chatService.startChatGame(chatId: widget.chatId, mode: mode);
    } on ChatServiceException catch (e) {
      _handleGameError(e, 'No se pudo iniciar el reto.');
    } catch (_) {
      _snack('No se pudo iniciar el reto.');
    }
  }

  Future<void> _inviteSparkFromJourney() async {
    final SparkService? spark = widget.sparkService;
    if (spark == null) return;
    try {
      final String sessionId = await spark.invite(
        matchId: widget.chatId,
        hostUid: widget.currentUid,
        guestUid: widget.other.uid,
      );
      if (!mounted) return;
      // Reutiliza la card de Spark existente abriendo la sala.
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => SparkGameScreen(
          service: spark,
          matchId: widget.chatId,
          sessionId: sessionId,
          currentUid: widget.currentUid,
          otherName: widget.other.displayName,
          onReport: () => _report(),
        ),
      ));
    } catch (_) {
      _snack('No se pudo iniciar el juego.');
    }
  }

  Future<void> _startDoubleAnswerFlow(bool canSend) async {
    if (!canSend) {
      _snack('Este chat ya no esta disponible.');
      return;
    }
    final String? question = await _doubleAnswerQuestionDialog();
    if (question == null || question.trim().isEmpty || !mounted) return;
    try {
      await widget.chatService.startDoubleAnswer(
        chatId: widget.chatId,
        question: question.trim(),
      );
      _logMessageMetrics();
    } on ChatServiceException catch (e) {
      _handleGameError(e, 'No se pudo iniciar Doble Respuesta.');
    } catch (_) {
      _snack('No se pudo iniciar Doble Respuesta.');
    }
  }

  Future<String?> _doubleAnswerQuestionDialog() async {
    final TextEditingController controller = TextEditingController(
      text: IcebreakerCatalog.randomDoubleAnswer(),
    );
    final String? value = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Doble respuesta'),
        content: TextField(
          controller: controller,
          maxLength: 180,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Pregunta',
            hintText: 'Que quereis responder los dos?',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Crear'),
          ),
        ],
      ),
    );
    controller.dispose();
    return value;
  }

  Future<void> _submitDoubleAnswer(ChatMessage message) async {
    final DoubleAnswer? game = message.doubleAnswer;
    if (game == null || game.hasAnswered(_uid)) return;
    final TextEditingController controller = TextEditingController();
    final String? answer = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Tu respuesta'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(game.question),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLength: 240,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Escribe tu respuesta',
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Enviar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (answer == null || answer.trim().isEmpty || !mounted) return;
    try {
      await widget.chatService.submitDoubleAnswer(
        chatId: widget.chatId,
        messageId: message.id,
        answer: answer.trim(),
      );
    } on ChatServiceException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('No se pudo guardar la respuesta.');
    }
  }

  Future<void> _startTwoTruthsFlow(bool canSend) async {
    if (!canSend) {
      _snack('Este chat ya no esta disponible.');
      return;
    }
    final _TwoTruthsInput? input = await showModalBottomSheet<_TwoTruthsInput>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _TwoTruthsComposerSheet(),
    );
    if (input == null || !mounted) return;
    try {
      await widget.chatService.startTwoTruths(
        chatId: widget.chatId,
        statements: input.statements,
        lieIndex: input.lieIndex,
      );
      _logMessageMetrics();
    } on ChatServiceException catch (e) {
      _handleGameError(e, 'No se pudo iniciar Dos Verdades.');
    } catch (_) {
      _snack('No se pudo iniciar Dos Verdades.');
    }
  }

  Future<void> _guessTwoTruths(ChatMessage message, int guessIndex) async {
    try {
      await widget.chatService.guessTwoTruths(
        chatId: widget.chatId,
        messageId: message.id,
        guessIndex: guessIndex,
      );
    } on ChatServiceException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('No se pudo responder el juego.');
    }
  }

  /// Registra `messageSent` y, si es el primer mensaje real del chat,
  /// `conversationStarted` (una sola vez).
  void _logMessageMetrics() {
    final String me = widget.currentUid;
    widget.metrics?.log(FeedMetricsService.messageSent,
        uid: me, targetUid: widget.other.uid);
    if (_realMessageCount == 0 && !_conversationLogged) {
      _conversationLogged = true;
      widget.metrics?.log(FeedMetricsService.firstMessageSent,
          uid: me, targetUid: widget.other.uid);
      widget.metrics?.log(FeedMetricsService.conversationStarted,
          uid: me, targetUid: widget.other.uid);
    }
  }

  /// Envía (o reintenta) un mensaje optimista y reconcilia su estado.
  Future<void> _deliver(_OutgoingMessage out) async {
    if (mounted) setState(() => out.failed = false);
    try {
      // Si hay un Duelo de Química activo, el mensaje se etiqueta con la sesión
      // (la IA solo analiza esos 5 min). Si no, mensaje normal.
      final String? gameSession = (_activeGameSessionId != null &&
              _activeGameEndsAt != null &&
              _activeGameEndsAt!.isAfter(DateTime.now()))
          ? _activeGameSessionId
          : null;
      final String id = await widget.chatService.sendMessage(
          chatId: widget.chatId, text: out.text, gameSessionId: gameSession);
      // Guarda el id real: el stream lo confirmará y se podará el optimista.
      if (mounted) setState(() => out.realId = id);
    } on ChatServiceException catch (e) {
      if (mounted) setState(() => out.failed = true);
      _snack(e.message);
    } catch (_) {
      if (mounted) setState(() => out.failed = true);
      _snack('No se pudo enviar. Toca para reintentar.');
    }
  }

  Future<void> _openBombImage(ChatMessage message) async {
    try {
      final Uint8List bytes = await widget.chatService.openBombImage(
        chatId: widget.chatId,
        messageId: message.id,
      );
      if (bytes.isEmpty || !mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _BombImageViewer(bytes: bytes),
      ));
    } on ChatServiceException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('No se pudo abrir la foto bomba.');
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  /// Error de un minijuego. Qué fallaba: el backend rechaza con
  /// `resource-exhausted` cuando se agota el cupo diario del plan (Free: 1 al
  /// día, Plus: 5, Pro: ilimitado) y el cliente lo pintaba como un snackbar
  /// genérico sin acentos: parecía que el juego estaba roto, no que fuera un
  /// límite del plan. Ahora se explica y se ofrece el paywall.
  void _handleGameError(ChatServiceException e, String fallback) {
    if (e.code == 'resource-exhausted') {
      _showGameLimitDialog();
      return;
    }
    _snack(e.message.isEmpty ? fallback : e.message);
  }

  void _showGameLimitDialog() {
    if (!mounted) return;
    final VoidCallback? upgrade = widget.onOpenUpgrade;
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        backgroundColor: context.colors.surface,
        title: const Text('Has agotado tus minijuegos de hoy'),
        content: const Text(
          'Tu plan incluye un número limitado de minijuegos al día (Doble '
          'respuesta y Dos verdades y una mentira).\n\nMañana vuelves a tener '
          'partidas, o pasa a Plus para jugar más cada día y a Pro para '
          'jugar sin límite.\n\nMientras tanto puedes seguir con el Duelo de '
          'Química, Attra Spark y las aperturas guiadas: no consumen cupo.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Entendido'),
          ),
          if (upgrade != null)
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                upgrade();
              },
              child: const Text('Ver planes'),
            ),
        ],
      ),
    );
  }

  Future<void> _openProfile() async {
    final Future<SeedProfile?> Function(String uid)? loader =
        widget.loadProfile;
    if (loader == null) return;
    final NavigatorState nav = Navigator.of(context);
    // Si el chat aún no ha llegado (se entró por un push o un enlace y se tocó
    // la cabecera enseguida) se consulta antes de enseñar nada. Sin chat o con
    // error, no: es una puerta de seguridad y se cierra ante la duda.
    Chat? chat = _chat;
    if (!_chatLoaded) {
      try {
        chat = await widget.chatService.observeChatById(widget.chatId).first;
      } catch (_) {
        chat = null;
      }
      if (!mounted) return;
    }
    if (!(chat?.allowsProfileAccess ?? false)) {
      _snack('Este perfil ya no está disponible.');
      return;
    }
    // El chat no basta: tras "Cerrar con elegancia", "Deshacer match" deja el
    // chat `closed` y firmado, igual que un archivo; solo el match sabe que el
    // par terminó. Sin doc de match manda el chat; si no se puede leer, no.
    UserMatch? match;
    bool matchUnknown = false;
    try {
      match = await widget.matchService
          .observeMatchById(chat?.matchId ?? widget.chatId)
          .first;
    } catch (_) {
      matchUnknown = true;
    }
    if (!mounted) return;
    if (matchUnknown || (match?.isUndone ?? false)) {
      _snack('Este perfil ya no está disponible.');
      return;
    }
    SeedProfile? profile;
    try {
      profile = await loader(widget.other.uid);
    } catch (_) {
      profile = null;
    }
    if (!mounted) return;
    if (profile == null) {
      _snack('No se pudo cargar el perfil.');
      return;
    }
    nav.push(MaterialPageRoute<void>(
      builder: (_) => ProfileViewScreen(
        profile: profile!,
        matchService: widget.matchService,
      ),
    ));
  }

  Future<void> _respondProposal(String messageId, String response) async {
    try {
      await widget.chatService.respondDateProposal(
        chatId: widget.chatId,
        messageId: messageId,
        response: response,
      );
      if (response == 'accepted') {
        widget.metrics?.log(FeedMetricsService.dateAccepted,
            uid: widget.currentUid, targetUid: widget.other.uid);
      }
    } on ChatServiceException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('No se pudo responder la propuesta.');
    }
  }

  bool get _datePlansActive =>
      widget.datePlansEnabled && widget.datePlanService != null;

  /// Flujo de "proponer plan": Attra Plans (multi-opción) si está activo; si no,
  /// Date Builder si está habilitado, o la propuesta de cita directa.
  Future<void> _proposePlanFlow(bool canSend) {
    if (_datePlansActive) return _openDatePlanProposal(canSend);
    return widget.dateBuilderEnabled
        ? _openDateBuilder(canSend)
        : _proposeDate(canSend);
  }

  /// Attra Plans: la acción de "proponer plan" abre preferencias rápidas y
  /// genera 3 opciones con reglas + Places (Fase 2); o pasa a modo manual.
  Future<void> _openDatePlanProposal(bool canSend) async {
    final DatePlanService? service = widget.datePlanService;
    if (!canSend || service == null) {
      _snack('Este chat ya no está disponible.');
      return;
    }
    final PlanPreferencesResult? result =
        await PlanPreferencesSheet.show(context);
    if (result == null || !mounted) return;
    if (result.manual) {
      await _createManualDatePlan(service);
      return;
    }
    await _generateDatePlan(service, result.preferences);
  }

  /// Genera la propuesta con IA/reglas + Places a partir de las preferencias.
  Future<void> _generateDatePlan(
      DatePlanService service, PlanPreferences prefs) async {
    if (!mounted) return;
    _snack('Buscando planes reales…');
    try {
      final String planId = await service.generatePlans(
        chatId: widget.chatId,
        zone: prefs.zone,
        dateRange: prefs.dateRange,
        timeWindow: prefs.timeWindow,
        budget: prefs.budget,
        planType: prefs.planType,
      );
      if (planId.isEmpty) {
        if (mounted) _snack('No se pudo generar la propuesta.');
        return;
      }
      widget.metrics?.log(FeedMetricsService.dateProposed,
          uid: _uid, targetUid: widget.other.uid);
      _logMessageMetrics();
      if (mounted) _snack('Propuesta lista ✨');
    } on DatePlanServiceException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('No se pudo generar la propuesta.');
    }
  }

  /// Fase 1: compone 1-3 opciones manuales y crea la propuesta.
  Future<void> _createManualDatePlan(DatePlanService service) async {
    final DatePlanProposalInput? input =
        await DatePlanProposalSheet.show(context);
    if (input == null || !mounted) return;
    try {
      await service.createManualProposal(
        chatId: widget.chatId,
        options: input.options,
        city: input.city,
        zone: input.zone,
        privacyMode: input.privacyMode,
      );
      widget.metrics?.log(FeedMetricsService.dateProposed,
          uid: _uid, targetUid: widget.other.uid);
      _logMessageMetrics();
      if (mounted) _snack('Propuesta enviada ✨');
    } on DatePlanServiceException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('No se pudo enviar la propuesta.');
    }
  }

  /// Abre el Date Builder (si está habilitado) para componer un plan y luego
  /// pasa al sheet de propuesta con el lugar/nota ya prefilados.
  Future<void> _openDateBuilder(bool canSend) async {
    if (!canSend) {
      _snack('Este chat ya no está disponible.');
      return;
    }
    final DatePlanSuggestion? plan =
        await showDateBuilderSheet(context, fullMode: widget.dateBuilderFull);
    if (plan == null || !mounted) return;
    await _proposeDate(canSend,
        prefillPlace: plan.placeName, prefillNote: plan.note);
  }

  Future<void> _proposeDate(
    bool canSend, {
    String prefillPlace = '',
    String prefillNote = '',
  }) async {
    if (!canSend) {
      _snack('Este chat ya no está disponible.');
      return;
    }
    final DateProposalInput? input = await DateProposalSheet.show(
      context,
      initialPlaceName: prefillPlace,
      initialNote: prefillNote,
    );
    if (input == null || !mounted) return;
    try {
      await widget.chatService.sendDateProposal(
        chatId: widget.chatId,
        proposedDate: input.dateIso,
        proposedTime: input.timeHm,
        placeName: input.placeName,
        placeAddress: input.placeAddress,
        note: input.note,
      );
      widget.metrics?.log(FeedMetricsService.dateProposed,
          uid: _uid, targetUid: widget.other.uid);
      _logMessageMetrics();
    } on ChatServiceException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('No se pudo enviar la propuesta.');
    }
  }

  Future<void> _onMenu(String value) async {
    switch (value) {
      case 'unread':
        try {
          await widget.chatService.markAsUnread(widget.chatId);
          if (mounted) Navigator.of(context).pop();
        } catch (_) {
          _snack('No se pudo marcar como no leído.');
        }
        break;
      case 'unmatch':
        if (await _confirm('Deshacer match',
            'Se cerrara el chat con ${widget.other.displayName}.')) {
          await _run(() => widget.matchService.unmatch(widget.chatId),
              'Match deshecho.');
        }
        break;
      case 'block':
        final SafetyActionResult result = await SafetyActions.block(
          context,
          matchService: widget.matchService,
          uid: widget.other.uid,
          displayName: widget.other.displayName,
        );
        if (mounted && result == SafetyActionResult.blocked) {
          Navigator.of(context).pop();
        }
        break;
      case 'coach':
        _openCoach();
        break;
      case 'close':
        await _closeGracefully();
        break;
      case 'report':
        await _report();
        break;
      case 'safedate_plan':
        await _openSafeDatePlan();
        break;
      case 'safedate_check':
        await _openSafetyCheck();
        break;
    }
  }

  /// Attra SafeDate Fase 6: revisión preventiva de la conversación (opt-in).
  Future<void> _openSafetyCheck() async {
    final SafeDateService? service = widget.safeDateService;
    if (service == null) return;
    await SafetyCheckSheet.run(context,
        service: service, chatId: widget.chatId);
  }

  /// Attra SafeDate: crea un plan de cita segura para este match. Plan PRIVADO
  /// (el otro no lo ve). Al crearlo, el backend programa los check-ins si la
  /// fase está activa.
  Future<void> _openSafeDatePlan() async {
    final SafeDateService? service = widget.safeDateService;
    if (service == null) return;
    final bool created = await CreatePlanSheet.show(
      context,
      uid: widget.currentUid,
      chatId: widget.chatId,
      service: service,
      otherName: widget.other.displayName,
      safePlacesEnabled: widget.safeDateSafePlacesEnabled,
    );
    if (created && mounted) {
      _snack('Plan de cita segura creado. Lo verás en SafeDate.');
    }
  }

  /// Attra Clear §6: card del follow-up post-cita. Aparece si la cita fue
  /// aceptada, pasaron ≥24h y el follow-up sigue pendiente.
  Widget _buildFollowUp(Chat? chat, bool canSend) {
    if (!widget.dateFollowupEnabled ||
        _followUpDismissed ||
        chat == null ||
        !canSend ||
        !chat.isDateFollowUpDue()) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.celebration_rounded,
              size: 20, color: AppColors.gold),
          const SizedBox(width: 10),
          Expanded(
            child: Text('¿Cómo fue tu cita con ${widget.other.displayName}?',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          TextButton(
            onPressed: () => _openFollowUp(canSend),
            child: const Text('Responder'),
          ),
        ],
      ),
    );
  }

  Future<void> _openFollowUp(bool canSend) async {
    final DateFollowUpAnswer? answer = await DateFollowUpSheet.show(context);
    if (answer == null || !mounted) return;
    setState(() => _followUpDismissed = true);
    _antiGhostingAnalytics.metrics?.log(
      AntiGhostingAnalytics.dateFollowupAnswered,
      uid: widget.currentUid,
      meta: <String, dynamic>{'answer': answer.wire},
    );
    try {
      await widget.chatService
          .answerDateFollowUp(chatId: widget.chatId, answer: answer.wire);
    } catch (_) {/* best-effort: el estado se reintenta en la próxima */}
    if (!mounted) return;
    switch (answer) {
      case DateFollowUpAnswer.keepTalking:
        _snack('¡Genial! Seguid hablando 💬');
        break;
      case DateFollowUpAnswer.noConnection:
      case DateFollowUpAnswer.preferEnd:
        if (widget.closeGracefullyEnabled) {
          await _closeGracefully();
        }
        break;
      case DateFollowUpAnswer.uncomfortable:
      case DateFollowUpAnswer.report:
        await _report();
        break;
    }
  }

  /// Attra Clear §5: tarjeta de nudge in-chat. Solo cuando es TU turno y la
  /// espera supera el primer umbral. Se puede ocultar esta sesión.
  Widget _buildNudge(Chat? chat, bool canSend) {
    if (!widget.nudgesEnabled ||
        _nudgeDismissed ||
        chat == null ||
        !canSend ||
        chat.lastMessageAt == null ||
        !chat.isMyTurn(widget.currentUid)) {
      return const SizedBox.shrink();
    }
    final Duration waited = DateTime.now().difference(chat.lastMessageAt!);
    final NudgeTier tier = nudgeTierForDuration(waited);
    if (!tier.isActive) return const SizedBox.shrink();

    // "Shown" una sola vez por nivel (evita spam de eventos en cada rebuild).
    final String key = '${chat.id}:${tier.name}';
    if (_nudgeShownKey != key) {
      _nudgeShownKey = key;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _antiGhostingAnalytics.logNudgeShown(
            tier: tier.name, hoursWaiting: waited.inHours);
      });
    }

    final bool canPropose = canSend;
    return AntiGhostingNudgeCard(
      tier: tier,
      canProposePlan: canPropose,
      canClose: widget.closeGracefullyEnabled,
      onAction: (NudgeAction action) => _onNudgeAction(action, tier, canSend),
    );
  }

  void _onNudgeAction(NudgeAction action, NudgeTier tier, bool canSend) {
    _antiGhostingAnalytics.logNudgeAction(tier: tier.name, action: action.name);
    switch (action) {
      case NudgeAction.reply:
        setState(() => _nudgeDismissed = true);
        _inputFocus.requestFocus();
        break;
      case NudgeAction.proposePlan:
        setState(() => _nudgeDismissed = true);
        _proposePlanFlow(canSend);
        break;
      case NudgeAction.closeGracefully:
        _closeGracefully();
        break;
      case NudgeAction.remindLater:
        setState(() => _nudgeDismissed = true);
        break;
    }
  }

  /// Attra Clear §3: abre el sheet de cierre con elegancia y, si el usuario
  /// confirma, envía el mensaje de despedida y cierra el chat (Cloud Function).
  // --- App Store validation: AI-guided helpers exposed from the chat ---

  void _openAiDemoChallenge() {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => const DemoChallengeScreen(),
    ));
  }

  /// Propone cómo seguir la conversación. NUNCA envía: deja el texto en la
  /// caja para que se lea, se cambie o se borre.
  ///
  /// Esto era una frase FIJA escrita a mano, en inglés, idéntica para cada
  /// persona y cada conversación, y se presentaba como "AI-suggested". Ahora lo
  /// propone de verdad el modelo a partir de los últimos mensajes.
  Future<void> _suggestReplies() async {
    final ReplySuggestionService? service = widget.replySuggestionService;
    if (service == null || _loadingSuggestions) return;
    setState(() => _loadingSuggestions = true);
    try {
      final List<String> propuestas =
          await service.suggest(chatId: widget.chatId);
      if (!mounted) return;
      setState(() {
        _suggestions = propuestas;
        _lastSuggestedAt = DateTime.now();
      });
      if (propuestas.isEmpty) _decir('No se me ocurre nada ahora mismo.');
    } on ReplySuggestionException catch (e) {
      if (!mounted) return;
      // Sin consentimiento no se insiste con un error: se ofrece darlo, que es
      // lo que la persona necesita hacer.
      if (e.needsConsent && widget.onRequestSuggestionConsent != null) {
        widget.onRequestSuggestionConsent!.call();
        return;
      }
      _decir(e.message);
    } finally {
      if (mounted) setState(() => _loadingSuggestions = false);
    }
  }

  /// Coloca la sugerencia elegida en la caja y quita el resto.
  void _usarSugerencia(String texto) {
    _input.text = texto;
    _input.selection = TextSelection.collapsed(offset: _input.text.length);
    _inputFocus.requestFocus();
    setState(() => _suggestions = const <String>[]);
  }

  void _decir(String mensaje) {
    final ScaffoldMessengerState? m = ScaffoldMessenger.maybeOf(context);
    m?.showSnackBar(SnackBar(content: Text(mensaje)));
  }

  /// ¿Se pinta el botón? La política vive en el dominio y está probada.
  bool get _ofrecerSugerencias {
    if (!widget.replySuggestionsEnabled ||
        widget.replySuggestionService == null) {
      return false;
    }
    return ReplySuggestionPolicy.shouldOffer(
      messages: _lastMessages,
      myUid: widget.currentUid,
      now: DateTime.now(),
      lastSuggestedAt: _lastSuggestedAt,
    );
  }

  void _openCoach() {
    // Analiza la conversación REAL: mensajes de cada uno, tiempo desde el último
    // y quién lo envió. Solo cuenta el intercambio humano (texto/media/propuesta/
    // minijuegos), no el contexto de apertura ni el sistema.
    final List<ChatMessage> convo = _lastMessages
        .where((ChatMessage m) =>
            m.type == MessageType.text ||
            m.type.isMedia ||
            m.type.isDateProposal ||
            m.type.isDoubleAnswer ||
            m.type.isTwoTruths)
        .toList(growable: false);
    int mine = 0;
    int theirs = 0;
    for (final ChatMessage m in convo) {
      if (m.senderId == widget.currentUid) {
        mine++;
      } else if (m.senderId == widget.other.uid) {
        theirs++;
      }
    }
    double hoursSinceLast = 0;
    bool iSentLast = false;
    if (convo.isNotEmpty) {
      final ChatMessage last = convo.last;
      final DateTime? t = last.createdAt;
      if (t != null) {
        hoursSinceLast = DateTime.now().difference(t).inMinutes / 60.0;
      }
      iSentLast = last.senderId == widget.currentUid;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => AntiGhostingCoachScreen(
        otherName: widget.other.displayName,
        myMessages: mine,
        theirMessages: theirs,
        hoursSinceLast: hoursSinceLast,
        iSentLast: iSentLast,
      ),
    ));
  }

  Future<void> _closeGracefully() async {
    final ClosureChoice? choice = await CloseConversationSheet.show(
      context,
      otherName: widget.other.displayName,
    );
    if (choice == null || !mounted) return;
    try {
      await widget.chatService.closeConversation(
        chatId: widget.chatId,
        reason: choice.reason,
        message: choice.message,
      );
      if (mounted) _snack('Conversación cerrada con respeto.');
    } on ChatServiceException catch (e) {
      _snack(e.code == 'failed-precondition'
          ? 'Esta conversación ya no está disponible.'
          : 'No se pudo cerrar la conversación.');
    } catch (_) {
      _snack('No se pudo cerrar la conversación.');
    }
  }

  Future<void> _run(Future<void> Function() action, String okMsg) async {
    try {
      await action();
      _snack(okMsg);
    } catch (e) {
      _snack('No se pudo completar la accion.');
    }
  }

  Future<bool> _confirm(String title, String message) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Confirmar')),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _report() async {
    await SafetyActions.report(
      context,
      matchService: widget.matchService,
      uid: widget.other.uid,
      displayName: widget.other.displayName,
      chatId: widget.chatId,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: _canOpenProfile ? _openProfile : null,
          child: Row(
            children: <Widget>[
              ValueListenableBuilder<double>(
                valueListenable: _bond,
                builder: (BuildContext context, double bond, Widget? avatar) =>
                    AttraBond(bond: bond, child: avatar!),
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: context.colors.surfaceHigh,
                  foregroundColor: context.colors.textPrimary,
                  child: widget.other.photoUrl.isEmpty
                      ? Text(widget.other.displayName.isNotEmpty
                          ? widget.other.displayName[0].toUpperCase()
                          : '?')
                      : ClipOval(
                          child: AttraImage(
                              url: widget.other.photoUrl,
                              width: 36,
                              height: 36,
                              alignment: const Alignment(0, -.55),
                              fallbackInitial: widget.other.displayName)),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(widget.other.displayName,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium),
              ),
              if (widget.other.verified)
                const Icon(Icons.verified,
                    color: violet,
                    size: 20,
                    semanticLabel: 'Perfil verificado'),
              if (_canOpenProfile) const Icon(Icons.chevron_right, size: 20),
            ],
          ),
        ),
        actions: <Widget>[
          PopupMenuButton<String>(
            onSelected: _onMenu,
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(
                  value: 'unread', child: Text('Marcar como no leído')),
              if (ChatDetailScreen.showExamples &&
                  kAppStoreValidationExperience) ...<PopupMenuEntry<String>>[
                const PopupMenuItem<String>(
                    value: 'coach', child: Text('Coach anti-ghosting')),
                const PopupMenuDivider(),
              ],
              if (widget.safeDatePlanEnabled && widget.safeDateService != null)
                const PopupMenuItem<String>(
                    value: 'safedate_plan', child: Text('Planear cita segura')),
              if (widget.safeDateAiRiskEnabled &&
                  widget.safeDateService != null)
                const PopupMenuItem<String>(
                    value: 'safedate_check', child: Text('Revisar seguridad')),
              if (widget.closeGracefullyEnabled)
                const PopupMenuItem<String>(
                    value: 'close', child: Text('Cerrar conversación')),
              const PopupMenuItem<String>(
                  value: 'unmatch', child: Text('Deshacer match')),
              const PopupMenuItem<String>(
                  value: 'block', child: Text('Bloquear')),
              const PopupMenuItem<String>(
                  value: 'report', child: Text('Reportar')),
            ],
          ),
        ],
      ),
      body: AttraContentFrame(
        child: StreamBuilder<Chat?>(
          stream: widget.chatService.observeChatById(widget.chatId),
          builder: (BuildContext context, AsyncSnapshot<Chat?> chatSnap) {
            final Chat? chat = chatSnap.data;
            _trackChat(chatSnap);
            final bool canSend = chat?.status.canSendMessages ?? true;
            return LayoutBuilder(
              builder: (BuildContext context, BoxConstraints bodyConstraints) =>
                  Column(
                children: <Widget>[
                  ConstrainedBox(
                    constraints: BoxConstraints(
                        maxHeight: bodyConstraints.maxHeight * 0.3),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          // Reto de IA arriba de la conversación. El chat normal sigue
                          // entero debajo.
                          if (ChatDetailScreen.showExamples &&
                              kAppStoreValidationExperience &&
                              canSend)
                            _ChatGuidedActions(
                              onStartChallenge: _openAiDemoChallenge,
                              onSuggestOpener: _suggestReplies,
                              onPlayGame: () => _openIcebreaker(canSend),
                            ),
                          // Match Journey (Fase 8): card de recorrido guiado. Opt-in, cerrable.
                          if (widget.journeyEnabled &&
                              canSend &&
                              !_journeyDismissed &&
                              _journey != null)
                            MatchJourneyCard(
                              journey: _journey!,
                              otherName: widget.other.displayName,
                              onIcebreaker: widget.icebreakersEnabled
                                  ? () => _openIcebreaker(canSend)
                                  : null,
                              onQuickGame: (widget.sparkEnabled &&
                                      widget.sparkService != null)
                                  ? _inviteSparkFromJourney
                                  : (widget.doubleAnswerEnabled ||
                                          widget.twoTruthsEnabled ||
                                          widget.icebreakersEnabled
                                      ? () => _openIcebreaker(canSend)
                                      : null),
                              onProposePlan: canSend
                                  ? () => _proposePlanFlow(canSend)
                                  : null,
                              onReactivate: widget.matchReactivationEnabled &&
                                      widget.icebreakersEnabled
                                  ? () => _openIcebreaker(canSend)
                                  : null,
                              onDismiss: () =>
                                  setState(() => _journeyDismissed = true),
                            ),
                          // Attra Spark (opcional, tras la feature flag). No bloquea el chat.
                          if (widget.sparkEnabled &&
                              widget.sparkService != null &&
                              canSend &&
                              !_sparkDismissed)
                            SparkEntryCard(
                              service: widget.sparkService!,
                              matchId: widget.chatId,
                              currentUid: widget.currentUid,
                              otherUid: widget.other.uid,
                              otherName: widget.other.displayName,
                              onReport: () => _report(),
                              onUseQuestion: _useSparkQuestion,
                              onDismiss: () =>
                                  setState(() => _sparkDismissed = true),
                            ),
                          // Attra Clear §6: follow-up post-cita "¿Cómo fue la cita?".
                          _buildFollowUp(chat, canSend),
                          // Attra Clear §5: nudge in-chat si llevas tiempo sin responder.
                          _buildNudge(chat, canSend),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                      child:
                          _messageList(persistedStatus: chat?.journeyStatus)),
                  // Attra Plans: propuesta activa del match sobre el composer.
                  if (_datePlansActive && canSend && chat != null)
                    DatePlansStrip(
                      matchId: chat.matchId,
                      chatId: widget.chatId,
                      currentUid: widget.currentUid,
                      service: widget.datePlanService!,
                      onConfirmed: () => widget.metrics?.log(
                          FeedMetricsService.dateAccepted,
                          uid: widget.currentUid,
                          targetUid: widget.other.uid),
                    ),
                  if (_uploadingMedia)
                    AttraInlineLoader(label: _uploadingLabel),
                  if (!canSend)
                    _ClosedBanner(chat: chat, currentUid: widget.currentUid)
                  else if (_recording)
                    _RecordingBar(
                      elapsed: _recordElapsed,
                      onCancel: _cancelRecording,
                      onSend: _stopAndSend,
                    )
                  else ...<Widget>[
                    if (_ofrecerSugerencias || _suggestions.isNotEmpty)
                      _SuggestionBar(
                        suggestions: _suggestions,
                        loading: _loadingSuggestions,
                        onAsk: _suggestReplies,
                        onPick: _usarSugerencia,
                        onDismiss: () =>
                            setState(() => _suggestions = const <String>[]),
                      ),
                    if (canSend &&
                        bodyConstraints.maxHeight >= 520 &&
                        MediaQuery.viewInsetsOf(context).bottom == 0)
                      Center(
                          child: OutlinedButton.icon(
                        onPressed: () => _proposePlanFlow(canSend),
                        style: OutlinedButton.styleFrom(
                            foregroundColor: context.colors.accent,
                            side: BorderSide(color: context.colors.accent),
                            shape: const StadiumBorder()),
                        icon:
                            const Icon(Icons.calendar_today_outlined, size: 18),
                        label: const Text('Proponer una cita'),
                      )),
                    _Composer(
                      maxLines: bodyConstraints.maxHeight < 500 ? 2 : 4,
                      controller: _input,
                      focusNode: _inputFocus,
                      sending: false,
                      onSend: () => _send(canSend),
                      onPropose: () => _proposePlanFlow(canSend),
                      onPhoto: () => _pickAndSendImage(canSend),
                      onBombPhoto: () => _pickAndSendImage(canSend, bomb: true),
                      showGames: _gamesAvailable,
                      onGames: () => _openIcebreaker(canSend),
                      onMic: () => _startRecording(canSend),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _messageList({String? persistedStatus}) {
    return StreamBuilder<List<ChatMessage>>(
      key: ValueKey<int>(_messagesAttempt),
      stream: _messageStream,
      builder:
          (BuildContext context, AsyncSnapshot<List<ChatMessage>> snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Semantics(
                    liveRegion: true,
                    child: Text('No se pudieron cargar los mensajes.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge),
                  ),
                  const SizedBox(height: 12),
                  TextButton.icon(
                    onPressed: _retryMessages,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Reintentar'),
                  ),
                ],
              ),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: AttraWaiting());
        }
        final List<ChatMessage> messages = snapshot.data ?? <ChatMessage>[];
        _lastMessages = messages;
        _measureBond(messages);

        // Cuenta de mensajes "reales" (texto/media/propuesta), cacheada para
        // detectar el primer mensaje (conversationStarted). No requiere setState.
        _realMessageCount = messages
            .where((ChatMessage m) =>
                m.type == MessageType.text ||
                m.type.isMedia ||
                m.type.isDateProposal ||
                m.type.isDoubleAnswer ||
                m.type.isTwoTruths)
            .length;
        _journey = _deriveJourney(messages, persistedStatus: persistedStatus);

        // Vigila el duelo más reciente desde la PANTALLA (no desde la burbuja):
        // así el cierre por tiempo se dispara aunque la tarjeta esté fuera de
        // pantalla. Fuera del ciclo de build para no llamar a setState durante él.
        String? latestGameSession;
        for (final ChatMessage m in messages) {
          if (m.type.isChatGame && (m.gameSessionId ?? '').isNotEmpty) {
            latestGameSession = m.gameSessionId;
          }
        }
        if (latestGameSession != _trackedGameSessionId) {
          final String? next = latestGameSession;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _trackGameSession(next);
          });
        }

        // Reconciliación: el stream confirma los optimistas por su id real.
        final Set<String> streamIds =
            messages.map((ChatMessage m) => m.id).toSet();
        if (_outgoing.any((_OutgoingMessage o) =>
            o.realId != null && streamIds.contains(o.realId))) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            setState(() => _outgoing.removeWhere((_OutgoingMessage o) =>
                o.realId != null && streamIds.contains(o.realId)));
          });
        }
        // Optimistas aún no confirmados (se pintan al instante).
        final List<_OutgoingMessage> pending = _outgoing
            .where((_OutgoingMessage o) =>
                o.realId == null || !streamIds.contains(o.realId))
            .toList(growable: false);

        if (messages.isEmpty && pending.isEmpty) {
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: <Widget>[
                  // Tu gota se va acercando según escribes el primer mensaje.
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _input,
                    builder: (BuildContext context, TextEditingValue v, _) =>
                        AttraAttraction(
                      scene: AttractionScene.approach,
                      progress: math.min(1, v.text.trim().length / 24),
                      formsOnEntry: true,
                      height: 128,
                      tone: MercuryTone.onSurface(context),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text('Aún no hay mensajes. Saluda 👋',
                      textAlign: TextAlign.center),
                ],
              ),
            ),
          );
        }
        return ListView.builder(
          reverse: true,
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.pageInset(context),
            vertical: AppSpacing.lg,
          ),
          itemCount: messages.length +
              pending.length +
              (messages.length >= _historyLimit ? 1 : 0),
          itemBuilder: (BuildContext context, int index) {
            // Bloque optimista al fondo (índices 0..pending.length-1).
            if (index < pending.length) {
              final _OutgoingMessage o = pending[pending.length - 1 - index];
              return _TextBubble(
                text: o.text,
                mine: true,
                pending: !o.failed,
                failed: o.failed,
                onRetry: o.failed ? () => _deliver(o) : null,
              );
            }
            final int mIndex = index - pending.length;
            if (mIndex == messages.length) {
              return TextButton(
                  onPressed: () => setState(() {
                        _historyLimit += 100;
                        _messageStream = widget.chatService
                            .history(widget.chatId, _historyLimit);
                      }),
                  child: const Text('Cargar mensajes anteriores'));
            }
            final ChatMessage m = messages[messages.length - 1 - mIndex];
            final bool mine = m.senderId == widget.currentUid;
            if (m.type == MessageType.system) {
              return _SystemLine(text: m.text);
            }
            if (m.type.isContext) {
              return _ContextBubble(message: m, mine: mine);
            }
            if (m.type.isBombImage && m.media != null) {
              return _BombImageBubble(
                message: m,
                mine: mine,
                onOpen: () => _openBombImage(m),
              );
            }
            if ((m.type.isImage || m.type.isVoiceNote) && m.media != null) {
              return _privateMedia(m, mine);
            }
            if (m.type.isDateProposal && m.dateProposal != null) {
              return _DateProposalBubble(
                message: m,
                proposal: m.dateProposal!,
                mine: mine,
                onRespond: (String response) =>
                    _respondProposal(m.id, response),
              );
            }
            if (m.type.isDoubleAnswer && m.doubleAnswer != null) {
              return _DoubleAnswerBubble(
                game: m.doubleAnswer!,
                currentUid: widget.currentUid,
                otherName: widget.other.displayName,
                mine: mine,
                onAnswer: () => _submitDoubleAnswer(m),
              );
            }
            if (m.type.isTwoTruths && m.twoTruths != null) {
              return _TwoTruthsBubble(
                game: m.twoTruths!,
                mine: mine,
                onGuess: (int guess) => _guessTwoTruths(m, guess),
              );
            }
            if (m.type.isChatGame && (m.gameSessionId ?? '').isNotEmpty) {
              return _ChatGameBubble(
                chatId: widget.chatId,
                sessionId: m.gameSessionId!,
                currentUid: widget.currentUid,
                chatService: widget.chatService,
                onAbandon: (String sid) => widget.chatService
                    .abandonChatGame(chatId: widget.chatId, sessionId: sid),
              );
            }
            return _TextBubble(text: m.text, mine: mine);
          },
        );
      },
    );
  }
}

class _ChatGuidedActions extends StatelessWidget {
  const _ChatGuidedActions({
    required this.onStartChallenge,
    required this.onSuggestOpener,
    required this.onPlayGame,
  });

  final VoidCallback onStartChallenge;
  final VoidCallback onSuggestOpener;
  final VoidCallback onPlayGame;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return ExpansionTile(
      key: const ValueKey<String>('chat-guided-actions'),
      tilePadding:
          EdgeInsets.symmetric(horizontal: AppSpacing.pageInset(context)),
      childrenPadding: EdgeInsets.fromLTRB(AppSpacing.pageInset(context), 0,
          AppSpacing.pageInset(context), AppSpacing.md),
      shape: const RoundedRectangleBorder(),
      collapsedShape: const RoundedRectangleBorder(),
      iconColor: context.colors.textSecondary,
      collapsedIconColor: context.colors.textSecondary,
      leading: Icon(Icons.auto_awesome_outlined,
          color: context.colors.textSecondary, size: 20),
      title: Text('AI Challenge', style: theme.textTheme.titleMedium),
      children: <Widget>[
        Text(
          'Start an AI-guided challenge to break the ice and keep the '
          'conversation flowing.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            TextButton.icon(
              onPressed: onStartChallenge,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Start Challenge'),
            ),
            TextButton.icon(
              onPressed: onSuggestOpener,
              icon: const Icon(Icons.lightbulb_outline_rounded),
              label: const Text('Suggest opener'),
            ),
            TextButton.icon(
              onPressed: onPlayGame,
              icon: const Icon(Icons.sports_esports_rounded),
              label: const Text('Play quick game'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Tarjeta del "Duelo de Química" dentro del chat. Observa la sesión en vivo y
/// pinta el estado: invitación (aceptar/rechazar), reto activo (cuenta atrás) y
/// resultado de la IA.
///
/// SOLO presenta: el seguimiento de la sesión activa y el cierre por tiempo
/// viven en la pantalla, porque esta tarjeta se destruye al salir del viewport
/// y con ella moría el temporizador que cerraba el reto.
class _ChatGameBubble extends StatefulWidget {
  const _ChatGameBubble({
    required this.chatId,
    required this.sessionId,
    required this.currentUid,
    required this.chatService,
    required this.onAbandon,
  });

  final String chatId;
  final String sessionId;
  final String currentUid;
  final ChatService chatService;
  final Future<void> Function(String sessionId) onAbandon;

  @override
  State<_ChatGameBubble> createState() => _ChatGameBubbleState();
}

class _ChatGameBubbleState extends State<_ChatGameBubble> {
  ChatGameSession? _session;
  StreamSubscription<ChatGameSession?>? _sub;
  Timer? _ticker;
  bool _responding = false;

  @override
  void initState() {
    super.initState();
    _sub = widget.chatService
        .observeGameSession(widget.chatId, widget.sessionId)
        .listen(_onSession);
    // Solo refresca la cuenta atrás visible; el cierre lo dispara la pantalla.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final ChatGameSession? s = _session;
      if (s != null && s.status.isActive) setState(() {});
    });
  }

  void _onSession(ChatGameSession? s) {
    if (!mounted) return;
    setState(() => _session = s);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _respond(bool accept) async {
    if (_responding) return;
    setState(() => _responding = true);
    try {
      await widget.chatService.respondChatGame(
          chatId: widget.chatId, sessionId: widget.sessionId, accept: accept);
    } catch (_) {/* el stream reflejará el estado */} finally {
      if (mounted) setState(() => _responding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ChatGameSession? s = _session;
    if (s == null) return const SizedBox.shrink();
    final bool mine = s.creatorUserId == widget.currentUid;
    final ThemeData theme = Theme.of(context);

    Widget shell(List<Widget> children) => Container(
          margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: context.colors.surfaceHigh,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: children),
        );

    final Widget header = Row(
      children: <Widget>[
        Icon(Icons.bolt_rounded, color: context.colors.accent, size: 20),
        const SizedBox(width: 8),
        Text(
            s.mode.isCoffee
                ? 'Reto Café · Duelo de Química'
                : 'Duelo de Química',
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w600)),
      ],
    );

    switch (s.status) {
      case ChatGameStatus.pending:
      case ChatGameStatus.accepted:
        final bool iAccepted = s.hasAccepted(widget.currentUid);
        return shell(<Widget>[
          header,
          const SizedBox(height: 8),
          Text(
            mine
                ? 'Has retado a un duelo de 5 min. Esperando que acepte…'
                : '¡Te retan a un duelo de conversación de 5 minutos! La IA '
                    'analizará solo esos 5 min y dictará el resultado.',
            style: theme.textTheme.bodyMedium,
          ),
          if (!mine && !iAccepted) ...<Widget>[
            const SizedBox(height: 12),
            Row(children: <Widget>[
              Expanded(
                child: FilledButton(
                  onPressed: _responding ? null : () => _respond(true),
                  child: const Text('Aceptar reto'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: _responding ? null : () => _respond(false),
                child: const Text('Ahora no'),
              ),
            ]),
          ] else if (iAccepted && !mine) ...<Widget>[
            const SizedBox(height: 8),
            Text('Has aceptado. Empezando…',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: context.colors.textSecondary)),
          ],
        ]);

      case ChatGameStatus.active:
        final int secs = s.secondsLeft();
        final String mm = (secs ~/ 60).toString();
        final String ss = (secs % 60).toString().padLeft(2, '0');
        return shell(<Widget>[
          Row(children: <Widget>[
            Expanded(child: header),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: context.colors.accent,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text('$mm:$ss',
                  style: TextStyle(
                      color: context.colors.onAccent,
                      fontWeight: FontWeight.w800)),
            ),
          ]),
          const SizedBox(height: 10),
          Text(s.themeTitle.isNotEmpty ? s.themeTitle : 'Hablad sin parar 😄',
              style: theme.textTheme.bodyLarge
                  ?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text('Escribid en el chat. La IA analizará estos 5 minutos.',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: context.colors.textSecondary)),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => widget.onAbandon(s.id),
              child: const Text('Salir del reto'),
            ),
          ),
        ]);

      case ChatGameStatus.completed:
        return _ChatGameResult(session: s, currentUid: widget.currentUid);

      case ChatGameStatus.cancelled:
      case ChatGameStatus.abandoned:
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: context.colors.surfaceHigh,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            s.status == ChatGameStatus.cancelled
                ? 'Reto no aceptado.'
                : 'Reto cancelado. Sin problema 😊',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: context.colors.textSecondary),
          ),
        );
    }
  }
}

/// Card de resultado de la IA (ganador/empate, química, mejor momento, plan).
class _ChatGameResult extends StatelessWidget {
  const _ChatGameResult({required this.session, required this.currentUid});

  final ChatGameSession session;
  final String currentUid;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ChatGameResult? r = session.result;
    if (r == null) return const SizedBox.shrink();
    final bool iWon = r.winnerUserId != null && r.winnerUserId == currentUid;
    final String headline = r.noWinner
        ? 'Sin ganador esta vez'
        : r.isDraw
            ? '¡Empate de química! 💞'
            : (iWon ? '¡Has ganado! 🎉' : 'Resultado del duelo');

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.brandGraphite,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(children: <Widget>[
            const Icon(Icons.auto_awesome_rounded,
                color: Colors.white, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(headline,
                  style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white, fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 8),
          if (r.reason.isNotEmpty)
            Text(r.reason,
                style: const TextStyle(color: Colors.white, height: 1.3)),
          const SizedBox(height: 10),
          _chip('💘 Química ${r.chemistryScore}/100'),
          if (r.bestMoment.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            _chip('🌟 "${r.bestMoment}"'),
          ],
          if (r.suggestedDatePlan != null) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('Plan sugerido · ${r.suggestedDatePlan!.title}',
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(r.suggestedDatePlan!.description,
                      style: const TextStyle(color: Colors.white)),
                ],
              ),
            ),
          ],
          if (r.followUpMessage.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Text(r.followUpMessage,
                style: const TextStyle(
                    color: Colors.white, fontStyle: FontStyle.italic)),
          ],
          const SizedBox(height: 8),
          const Text(
            'Solo una dinámica divertida. Quedad siempre en un lugar público.',
            style: TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _chip(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text, style: const TextStyle(color: Colors.white)),
      );
}

/// Mensaje de texto saliente pintado de forma optimista (antes de que el
/// backend lo confirme). [realId] se rellena cuando la función responde; el
/// stream con ese id permite podar este optimista.
class _OutgoingMessage {
  _OutgoingMessage({required this.text})
      : localId = 'local_${DateTime.now().microsecondsSinceEpoch}',
        createdAt = DateTime.now();

  final String localId;
  final String text;
  final DateTime createdAt;
  String? realId;
  bool failed = false;
}

class _TextBubble extends StatelessWidget {
  const _TextBubble({
    required this.text,
    required this.mine,
    this.pending = false,
    this.failed = false,
    this.onRetry,
  });

  final String text;
  final bool mine;
  final bool pending;
  final bool failed;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Widget bubble = Container(
          margin:
              const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xs),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg, vertical: AppSpacing.md),
          constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.86),
          decoration: BoxDecoration(
            color: mine ? violet : context.colors.surfaceHigh,
            borderRadius: BorderRadius.circular(25),
          ),
          child: Text(text,
              style: theme.textTheme.bodyLarge
                  ?.copyWith(color: mine ? night : context.colors.textPrimary)),
        );

        // Estado del optimista (reloj = enviando, error = fallido + reintentar).
        Widget? status;
        if (failed) {
          status = TextButton.icon(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              textStyle: theme.textTheme.bodySmall,
            ),
            icon: const Icon(Icons.error_outline_rounded, size: 16),
            label: const Text('Reintentar'),
          );
        } else if (pending) {
          status = Padding(
            padding: const EdgeInsets.only(right: 4, bottom: 4),
            child: Icon(Icons.schedule_rounded,
                size: 12, color: context.colors.textMuted),
          );
        }

        return Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Opacity(
            opacity: pending ? 0.85 : 1,
            child: Column(
              crossAxisAlignment:
                  mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: <Widget>[bubble, if (status != null) status],
            ),
          ),
        );
      },
    );
  }
}

class _DoubleAnswerBubble extends StatelessWidget {
  const _DoubleAnswerBubble({
    required this.game,
    required this.currentUid,
    required this.otherName,
    required this.mine,
    required this.onAnswer,
  });

  final DoubleAnswer game;
  final String currentUid;
  final String otherName;
  final bool mine;
  final VoidCallback onAnswer;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool answered = game.hasAnswered(currentUid);
    final bool revealed = game.isRevealed;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(14),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.84),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.question_answer_rounded,
                    size: 18, color: context.colors.accent),
                const SizedBox(width: 6),
                Text('Doble respuesta',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 8),
            Text(game.question, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 10),
            if (revealed)
              ...game.answers.entries.map((MapEntry<String, String> entry) {
                final String who = entry.key == currentUid ? 'Tu' : otherName;
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: _MiniReveal(label: who, value: entry.value),
                );
              })
            else if (answered)
              Row(
                children: <Widget>[
                  Icon(Icons.lock_clock_rounded,
                      size: 16, color: context.colors.textMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('Respuesta guardada. Esperando al reveal.',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: context.colors.textMuted)),
                  ),
                ],
              )
            else
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: onAnswer,
                  child: const Text('Responder'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TwoTruthsBubble extends StatelessWidget {
  const _TwoTruthsBubble({
    required this.game,
    required this.mine,
    required this.onGuess,
  });

  final TwoTruths game;
  final bool mine;
  final ValueChanged<int> onGuess;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool canGuess = !mine && !game.isRevealed;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(14),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.84),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(Icons.psychology_alt_rounded,
                    size: 18, color: AppColors.gold),
                const SizedBox(width: 6),
                Text('Dos verdades y una mentira',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 8),
            for (int i = 0; i < game.statements.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    CircleAvatar(
                      radius: 12,
                      child: Text('${i + 1}',
                          style: const TextStyle(fontSize: 12)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(game.statements[i])),
                    if (game.isRevealed && game.lieIndex == i)
                      const Padding(
                        padding: EdgeInsets.only(left: 6),
                        child: Icon(Icons.close_rounded,
                            size: 18, color: AppColors.danger),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            if (game.isRevealed)
              Chip(
                label: Text(game.correct == true
                    ? 'Adivinado'
                    : 'La mentira era la ${((game.lieIndex ?? 0) + 1)}'),
              )
            else if (canGuess)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List<Widget>.generate(
                  game.statements.length,
                  (int i) => OutlinedButton(
                    onPressed: () => onGuess(i),
                    child: Text('Mentira ${i + 1}'),
                  ),
                ),
              )
            else
              Text('Esperando a que responda.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: context.colors.textMuted)),
          ],
        ),
      ),
    );
  }
}

class _MiniReveal extends StatelessWidget {
  const _MiniReveal({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label,
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: context.colors.textMuted)),
          const SizedBox(height: 2),
          Text(value),
        ],
      ),
    );
  }
}

class _ContextBubble extends StatelessWidget {
  const _ContextBubble({required this.message, required this.mine});

  final ChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final bool isAttra = message.type == MessageType.attraContext;
    final String url = message.relatedPhotoUrlSnapshot ?? '';
    final bool photoGone = message.relatedPhotoDeleted || url.isEmpty;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) => Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: SizedBox(
            width: constraints.maxWidth * 0.9,
            child: AttraPhotoNote(
              eyebrow: isAttra ? 'Te envió un Attra' : 'Respondió a tu foto',
              body: message.text.trim().isEmpty ? null : message.text,
              photo: photoGone
                  ? null
                  : Semantics(
                      button: true,
                      label: 'Abrir la foto de esta respuesta',
                      child: InkWell(
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) => _FullScreenImage(url: url))),
                        child: AspectRatio(
                          aspectRatio: 4 / 3,
                          child: AttraImage(
                              url: url, width: constraints.maxWidth * 0.9),
                        ),
                      ),
                    ),
              footer: photoGone
                  ? Text('Respondió a una foto que ya no está disponible',
                      style: Theme.of(context).textTheme.bodySmall)
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// Card de propuesta de cita. El receptor (mine==false) puede aceptar/rechazar
/// si sigue pendiente.
class _DateProposalBubble extends StatelessWidget {
  const _DateProposalBubble({
    required this.message,
    required this.proposal,
    required this.mine,
    required this.onRespond,
  });

  final ChatMessage message;
  final DateProposal proposal;
  final bool mine;
  final void Function(String response) onRespond;

  String _statusLabel(DateProposalStatus s) {
    switch (s) {
      case DateProposalStatus.pending:
        return 'Pendiente';
      case DateProposalStatus.accepted:
        return 'Aceptada';
      case DateProposalStatus.declined:
        return 'Rechazada';
      case DateProposalStatus.countered:
        return 'Contrapropuesta';
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool canRespond = !mine && proposal.isPending;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(14),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.event, size: 18, color: theme.colorScheme.primary),
                const SizedBox(width: 6),
                Text('Propuesta de cita',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(color: theme.colorScheme.primary)),
              ],
            ),
            const SizedBox(height: 8),
            _row(Icons.calendar_today, proposal.proposedDate),
            _row(Icons.schedule, proposal.proposedTime),
            _row(
                Icons.place_outlined,
                <String>[
                  proposal.placeName,
                  proposal.placeAddress,
                ].where((String s) => s.isNotEmpty).join(' · ')),
            if (proposal.note.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text(proposal.note, style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: 8),
            Chip(
              label: Text(_statusLabel(proposal.status)),
              visualDensity: VisualDensity.compact,
            ),
            if (canRespond) ...<Widget>[
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                      onPressed: () => onRespond('declined'),
                      child: const Text('Rechazar')),
                  const SizedBox(width: 6),
                  FilledButton(
                      onPressed: () => onRespond('accepted'),
                      child: const Text('Aceptar')),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(IconData icon, String text) {
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 16),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

class _TwoTruthsInput {
  const _TwoTruthsInput({required this.statements, required this.lieIndex});

  final List<String> statements;
  final int lieIndex;
}

class _TwoTruthsComposerSheet extends StatefulWidget {
  const _TwoTruthsComposerSheet();

  @override
  State<_TwoTruthsComposerSheet> createState() =>
      _TwoTruthsComposerSheetState();
}

class _TwoTruthsComposerSheetState extends State<_TwoTruthsComposerSheet> {
  final List<TextEditingController> _controllers = <TextEditingController>[
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
  ];
  int _lieIndex = 0;

  @override
  void dispose() {
    for (final TextEditingController controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  bool get _ready =>
      _controllers.every((TextEditingController c) => c.text.trim().isNotEmpty);

  void _submit() {
    if (!_ready) return;
    Navigator.of(context).pop(_TwoTruthsInput(
      statements: _controllers
          .map((TextEditingController c) => c.text.trim())
          .toList(growable: false),
      lieIndex: _lieIndex,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 14, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.colors.surfaceLine,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text('Dos verdades y una mentira',
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('Escribe tres frases y marca cual es la mentira.',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: context.colors.textSecondary)),
            const SizedBox(height: 14),
            for (int i = 0; i < _controllers.length; i++) ...<Widget>[
              TextField(
                controller: _controllers[i],
                maxLength: 140,
                decoration: InputDecoration(
                  labelText: 'Frase ${i + 1}',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 4),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List<Widget>.generate(
                _controllers.length,
                (int i) => ChoiceChip(
                  label: Text('Mentira ${i + 1}'),
                  selected: _lieIndex == i,
                  onSelected: (_) => setState(() => _lieIndex = i),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text('La frase marcada sera la mentira.',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: context.colors.textMuted)),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _ready ? _submit : null,
                icon: const Icon(Icons.psychology_alt_rounded),
                label: const Text('Crear juego'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.maxLines,
    required this.controller,
    required this.focusNode,
    required this.sending,
    required this.onSend,
    required this.onPropose,
    required this.onPhoto,
    required this.onBombPhoto,
    required this.showGames,
    required this.onGames,
    required this.onMic,
  });

  final int maxLines;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool sending;
  final VoidCallback onSend;
  final VoidCallback onPropose;
  final VoidCallback onPhoto;
  final VoidCallback onBombPhoto;
  final bool showGames;
  final VoidCallback onGames;
  final VoidCallback onMic;

  /// Abre la hoja con TODAS las acciones del chat (antes apretadas en la barra).
  void _openActions(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (BuildContext sheetCtx) {
        Widget tile(IconData icon, String title, VoidCallback onTap) {
          return ListTile(
            leading: Icon(icon, color: context.colors.accent),
            title: Text(title),
            onTap: () {
              Navigator.of(sheetCtx).pop();
              onTap();
            },
          );
        }

        return SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.colors.surfaceLine,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 8),
              tile(Icons.photo_outlined, 'Enviar foto', onPhoto),
              tile(Icons.visibility_off_outlined, 'Foto bomba', onBombPhoto),
              if (showGames)
                tile(Icons.casino_outlined, 'Juegos y rompehielos', onGames),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return ColoredBox(
      key: const ValueKey<String>('chat-composer'),
      color: context.colors.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(AppSpacing.pageInset(context),
              AppSpacing.md, AppSpacing.pageInset(context), AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                controller: controller,
                focusNode: focusNode,
                minLines: 1,
                maxLines: maxLines,
                style: theme.textTheme.bodyLarge,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                decoration: InputDecoration(
                  hintText: 'Escribe un mensaje…',
                  filled: true,
                  fillColor: context.colors.surfaceHigh,
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg, vertical: AppSpacing.md),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    borderSide:
                        BorderSide(color: theme.colorScheme.primary, width: 2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: <Widget>[
                  AttraPressFeedback(
                      enabled: !sending,
                      child: IconButton.filledTonal(
                        tooltip: 'Proponer plan',
                        onPressed: onPropose,
                        constraints: const BoxConstraints(
                            minWidth: AppSpacing.touchTarget,
                            minHeight: AppSpacing.touchTarget),
                        icon: const Icon(Icons.event_available_outlined),
                      )),
                  const SizedBox(width: AppSpacing.xs),
                  AttraPressFeedback(
                      enabled: !sending,
                      child: IconButton(
                        tooltip: 'Más',
                        onPressed: () => _openActions(context),
                        constraints: const BoxConstraints(
                            minWidth: AppSpacing.touchTarget,
                            minHeight: AppSpacing.touchTarget),
                        icon: const Icon(Icons.add_rounded),
                      )),
                  const Spacer(),
                  AttraPressFeedback(
                      enabled: !sending,
                      child: IconButton(
                        tooltip: 'Grabar nota de voz',
                        onPressed: onMic,
                        constraints: const BoxConstraints(
                            minWidth: AppSpacing.touchTarget,
                            minHeight: AppSpacing.touchTarget),
                        icon: const Icon(Icons.mic_none),
                      )),
                  const SizedBox(width: AppSpacing.xs),
                  AttraPressFeedback(
                      enabled: !sending,
                      child: IconButton.filled(
                        tooltip: 'Enviar mensaje',
                        onPressed: sending ? null : onSend,
                        constraints: const BoxConstraints(
                            minWidth: AppSpacing.touchTarget,
                            minHeight: AppSpacing.touchTarget),
                        icon: sending
                            ? const SizedBox(
                                width: 18, height: 18, child: AttraSpinner())
                            : const Icon(Icons.send),
                      )),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Barra mostrada mientras se graba una nota de voz: punto rojo + contador +
/// cancelar/enviar.
class _RecordingBar extends StatelessWidget {
  const _RecordingBar({
    required this.elapsed,
    required this.onCancel,
    required this.onSend,
  });

  final Duration elapsed;
  final VoidCallback onCancel;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String mm = (elapsed.inSeconds ~/ 60).toString();
    final String ss = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(AppSpacing.pageInset(context),
            AppSpacing.md, AppSpacing.pageInset(context), AppSpacing.sm),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.fiber_manual_record,
                    color: theme.colorScheme.error, size: 16),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text('Grabando…  $mm:$ss')),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                AttraPressFeedback(
                    child: TextButton(
                        onPressed: onCancel, child: const Text('Cancelar'))),
                const SizedBox(width: AppSpacing.sm),
                AttraPressFeedback(
                  child: IconButton.filled(
                    tooltip: 'Enviar',
                    onPressed: onSend,
                    constraints: const BoxConstraints(
                        minWidth: AppSpacing.touchTarget,
                        minHeight: AppSpacing.touchTarget),
                    icon: const Icon(Icons.send),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BombImageBubble extends StatefulWidget {
  const _BombImageBubble({
    required this.message,
    required this.mine,
    required this.onOpen,
  });

  final ChatMessage message;
  final bool mine;
  final Future<void> Function() onOpen;

  @override
  State<_BombImageBubble> createState() => _BombImageBubbleState();
}

class _BombImageBubbleState extends State<_BombImageBubble> {
  bool _opening = false;

  Future<void> _open() async {
    if (_opening || widget.mine || (widget.message.bomb?.isViewed ?? false)) {
      return;
    }
    setState(() => _opening = true);
    try {
      await widget.onOpen();
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool viewed = widget.message.bomb?.isViewed ?? false;
    final String subtitle = widget.mine
        ? (viewed ? 'Vista' : 'Enviada - sin abrir')
        : (viewed ? 'Ya fue vista' : 'Tocar para abrir una vez');

    return Align(
      alignment: widget.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: viewed || widget.mine ? null : _open,
          child: Container(
            constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.72),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: widget.mine
                  ? theme.colorScheme.primary
                  : theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: viewed
                    ? theme.colorScheme.outline
                    : theme.colorScheme.primary,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (_opening)
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: AttraSpinner(),
                  )
                else
                  Icon(
                    viewed
                        ? Icons.visibility_off_outlined
                        : Icons.timer_outlined,
                    color: widget.mine ? theme.colorScheme.onPrimary : null,
                  ),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        'Foto bomba',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: widget.mine
                              ? theme.colorScheme.onPrimary
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: widget.mine
                              ? theme.colorScheme.onPrimary
                                  .withValues(alpha: 0.8)
                              : context.colors.textMuted,
                        ),
                      ),
                    ],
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

/// Burbuja de imagen: miniatura con loader; al tocar abre el visor a pantalla
/// completa.
class _ImageBubble extends StatelessWidget {
  const _ImageBubble(
      {required this.media, required this.mine, required this.heroTag});

  final MediaInfo media;
  final bool mine;
  final Object heroTag;

  @override
  Widget build(BuildContext context) {
    final double maxW = MediaQuery.of(context).size.width * 0.62;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: GestureDetector(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) =>
                _FullScreenImage(url: media.downloadUrl, heroTag: heroTag),
          )),
          child: HeroMode(
              enabled: !MediaQuery.disableAnimationsOf(context),
              child: Hero(
                  tag: heroTag,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: ConstrainedBox(
                      constraints:
                          BoxConstraints(maxWidth: maxW, maxHeight: 320),
                      child: AttraImage(url: media.downloadUrl, width: maxW),
                    ),
                  ))),
        ),
      ),
    );
  }
}

/// Visor de imagen a pantalla completa con zoom.
class _FullScreenImage extends StatelessWidget {
  const _FullScreenImage({required this.url, this.heroTag});

  final String url;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final Widget photo = Image.network(url,
        errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined,
            color: Colors.white, size: 64));
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 4,
          child: heroTag == null
              ? photo
              : HeroMode(
                  enabled: !MediaQuery.disableAnimationsOf(context),
                  child: Hero(tag: heroTag!, child: photo),
                ),
        ),
      ),
    );
  }
}

class _BombImageViewer extends StatefulWidget {
  const _BombImageViewer({required this.bytes});

  final Uint8List bytes;

  @override
  State<_BombImageViewer> createState() => _BombImageViewerState();
}

class _BombImageViewerState extends State<_BombImageViewer> {
  bool _captured = false;

  @override
  void initState() {
    super.initState();
    // Protege la foto bomba mientras está abierta (Android la bloquea; iOS la
    // oculta/detecta; web es no-op). Se desactiva al cerrar.
    ScreenGuard.enable();
    ScreenGuard.addCaptureListeners(
      onScreenshot: _onCapture,
      onScreenRecord: _onCapture,
    );
  }

  @override
  void dispose() {
    ScreenGuard.removeCaptureListeners();
    ScreenGuard.disable();
    super.dispose();
  }

  void _onCapture() {
    if (!mounted) return;
    setState(() => _captured = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Foto bomba'),
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              _captured
                  ? 'Se detectó una captura de pantalla. El contenido es privado.'
                  : 'Esta vista ya fue consumida. Al salir no podras abrirla de nuevo.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: _captured ? const Color(0xFFFFB4A2) : Colors.white70),
            ),
          ),
          Expanded(
            child: Center(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Image.memory(
                  widget.bytes,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white,
                    size: 64,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ClosedBanner extends StatelessWidget {
  const _ClosedBanner({required this.chat, required this.currentUid});

  final Chat? chat;
  final String currentUid;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    // Attra Clear §3: si fue un cierre con elegancia, etiqueta respetuosa.
    final bool graceful = chat?.isGracefullyClosed ?? false;
    final String label;
    if (graceful) {
      label = (chat!.closedByMe(currentUid))
          ? 'Cerraste esta conversación con respeto'
          : 'Conversación cerrada con respeto';
    } else {
      label = 'Este chat ya no está disponible';
    }
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        color: theme.colorScheme.surfaceContainerHighest,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (graceful) ...<Widget>[
              Icon(Icons.verified_outlined,
                  size: 16, color: context.colors.textMuted),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Línea de sistema centrada (p. ej. el resumen automático de Attra Spark).
class _SystemLine extends StatelessWidget {
  const _SystemLine({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 24),
      child: Row(
        children: <Widget>[
          const Expanded(child: Divider()),
          Flexible(
            flex: 6,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: context.colors.textMuted),
              ),
            ),
          ),
          const Expanded(child: Divider()),
        ],
      ),
    );
  }
}

/// Barra de sugerencias de respuesta, encima de la caja de texto.
///
/// Dos estados: el botón para pedirlas, y las propuestas ya generadas. Nunca
/// envía nada por su cuenta; al tocar una, el texto va a la caja y la persona
/// decide. Se puede cerrar: quien no la quiera no tiene que usarla.
class _SuggestionBar extends StatelessWidget {
  const _SuggestionBar({
    required this.suggestions,
    required this.loading,
    required this.onAsk,
    required this.onPick,
    required this.onDismiss,
  });

  final List<String> suggestions;
  final bool loading;
  final VoidCallback onAsk;
  final ValueChanged<String> onPick;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    if (suggestions.isEmpty) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: TextButton.icon(
            onPressed: loading ? null : onAsk,
            icon: loading
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: AttraSpinner(),
                  )
                : const Icon(Icons.auto_awesome, size: 18),
            label: Text(loading ? 'Pensando…' : '¿Te ayudo a responder?'),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.auto_awesome,
                  size: 15, color: theme.colorScheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Toca una para editarla antes de enviar',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              AttraPressFeedback(
                child: IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: 'Cerrar sugerencias',
                  onPressed: onDismiss,
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // En columna y no en fila horizontal: son frases, y en un carrusel
          // lateral no se leen enteras sin desplazarlas una a una.
          ...suggestions.map(
            (String s) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: InkWell(
                key: ValueKey<String>('reply-suggestion-$s'),
                onTap: () => onPick(s),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(s, style: theme.textTheme.bodyMedium),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
