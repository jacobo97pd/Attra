import '../../chat/presentation/chats_screen.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:geolocator/geolocator.dart';
import '../../../widgets/attra_mercury.dart';
import '../../../widgets/attra_buttons.dart';
import '../../../widgets/attra_glass.dart';
import '../../../widgets/attra_violet.dart';
import 'violet_cover.dart';
import '../../../widgets/attra_motion.dart';

import '../../ads/data/ads_service.dart';
import '../../ads/presentation/feed_native_ad_card.dart';
import '../../ai_visual/data/ai_visual_service.dart';
import '../../anti_ghosting/data/anti_ghosting_analytics.dart';
import '../../anti_ghosting/data/pending_conversations_controller.dart';
import '../../anti_ghosting/domain/anti_ghosting_config.dart';
import '../../anti_ghosting/presentation/pending_limit_sheet.dart';
import '../../auth/data/device_location_source.dart';
import '../../auth/data/location_refresh_service.dart';
import '../../auth/data/platform_place_resolver.dart';
import '../../auth/domain/resolved_place.dart';
import '../../auth/domain/app_user.dart';
import '../../auth/domain/location_refresh_policy.dart';
import '../../chat/data/chat_service.dart';
import '../../match/data/match_service.dart';
import '../../match/domain/like.dart';
import '../../match/domain/match_flow_result.dart';
import '../../match/presentation/match_created_dialog.dart';
import '../../match/presentation/photo_response_sheet.dart';
import '../../match/presentation/prompt_response_sheet.dart';
import '../../profile/domain/profile_summary.dart';
import '../../profile/domain/profile_state.dart';
import '../../profile/presentation/profile_view_screen.dart';
import '../../safety/presentation/safety_actions.dart';
import '../../social/domain/intent_mode.dart';
import '../../monetization/data/boost_service.dart';
import '../../monetization/domain/boost.dart';
import '../../spark/data/spark_service.dart';
import '../../stories/data/story_service.dart';
import '../../stories/domain/story.dart';
import '../../stories/domain/story_wall.dart';
import '../../stories/presentation/blind_story_viewer_screen.dart';
import '../../stories/presentation/blind_wall_controller.dart';
import '../../stories/presentation/my_story_button.dart';
import '../../stories/presentation/profile_reveal_screen.dart';
import '../../stories/presentation/story_stack_card.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/attra_colors.dart';
import '../../../theme/app_spacing.dart';
import '../../../widgets/attra_image.dart';
import '../../../widgets/attra_editorial.dart';
import '../../../widgets/attra_states.dart';
import '../data/feed_metrics_service.dart';
import '../data/ranking_signals_repository.dart';
import '../domain/boost_ranker.dart';
import '../domain/feed_chrome.dart';
import '../domain/feed_exclusions.dart';
import '../domain/feed_filter.dart';
import '../domain/feed_filters.dart';
import '../domain/liked_me_ranker.dart';
import '../domain/ranking.dart';
import '../domain/ranking_config.dart';
import '../domain/rewind_policy.dart';
import '../domain/slow_dating.dart';
import '../domain/travel_scope.dart';
import '../../geo/data/travel_destination_resolvers.dart';
import '../../geo/domain/travel_destination_resolver.dart';
import 'feed_top_bar.dart';
import 'filters_screen.dart';
import 'quick_filter_sheet.dart';
import '../../../widgets/attra_alive.dart';

/// Feed de descubrimiento. Cada tarjeta es un perfil con scroll vertical
/// (todas las fotos + datos, estilo Hinge) y swipe horizontal para
/// pasar (izquierda) o dar like (derecha). Filtrado por interés de género.
class FeedScreen extends StatefulWidget {
  final ChatsScreen? conversations;

  /// La app activa la portada nueva. El resto de consumidores puede
  /// mantener la ficha editorial o probar ambas variantes.
  final bool violetCover;
  const FeedScreen({
    this.violetCover = false,
    this.conversations,
    super.key,
    required this.user,
    required this.onLoadSeedProfiles,
    required this.matchService,
    this.sparkService,
    this.sparkEnabled = false,
    required this.chatService,
    this.attrasBalance = 0,
    this.canComment = false,
    this.reloadToken = 0,
    this.visualSearchToken = 0,
    this.storyService,
    this.isPlus = false,
    this.canRewind = false,
    this.rewindUnlimited = false,
    this.onOpenUpgrade,
    this.aiVisualService,
    this.canUseVisualMatch = false,
    this.canSeeLikedMe = false,
    this.metrics,
    this.boostService,
    this.adsEnabled = false,
    this.travelPlanActive = false,
    this.entitlementsLoading = false,
    this.onOpenTravel,
    this.onTravelExpired,
    this.travelDestinationResolver,
    this.rankingSignals,
    this.rankingConfig = const RankingConfig(),
    this.antiGhostingConfig,
    this.pendingController,
    this.isBusy = false,
    this.isPro = false,
    this.onOpenChats,
    this.onOpenGroups,
    this.onDeviceLocation,
    this.locationSource,
    this.placeResolver,
    this.onChromeHiddenChanged,
    this.headerActions = const <Widget>[],
    this.onSaveFilters,
  });

  /// Guarda los filtros cada vez que el usuario los aplica (radio y edad en
  /// `preferences`, el resto en `preferences.feedFilters`). Antes vivían solo
  /// en memoria: el radio elegido y los "no negociables" se perdían al cerrar
  /// la app. null = no se guardan (tests, previsualizaciones).
  final Future<void> Function(FeedFilters filters)? onSaveFilters;

  /// Avisa cuando el usuario baja por una ficha (true) o vuelve a subir
  /// (false). El feed esconde su propia fila de filtros; el shell usa esto para
  /// esconder también la barra de navegación, como en Hinge.
  final ValueChanged<bool>? onChromeHiddenChanged;

  /// Acciones fijas a la derecha de la fila de filtros (campana, directo). Las
  /// pone el shell porque dependen de servicios que el feed no conoce.
  final List<Widget> headerActions;

  /// Attra Clear §2: límite suave de conversaciones pendientes. Si null o
  /// deshabilitado, el feed no aplica ningún bloqueo (comportamiento previo).
  final AntiGhostingConfig? antiGhostingConfig;
  final PendingConversationsController? pendingController;

  /// Modo ocupado activo (§4): exime del límite de pendientes (no penaliza).
  final bool isBusy;

  /// Para el límite por plan (free/plus/pro).
  final bool isPro;

  /// Abre la pestaña de chats (CTA "Ver conversaciones").
  final VoidCallback? onOpenChats;

  /// Modo Amigos: abre la pantalla de grupos. Si es null, no se muestra el
  /// acceso a grupos en el feed.
  final VoidCallback? onOpenGroups;

  /// Persiste la ubicación del dispositivo cuando el feed la obtiene o la
  /// refresca: escribe `users/{uid}.location` (con la marca de frescura) y
  /// republica `discovery/{uid}` para que los demás te vean donde estás.
  final PersistDeviceLocation? onDeviceLocation;

  /// Acceso al GPS. Inyectable SOLO para pruebas: en producción es
  /// [GeolocatorLocationSource].
  final DeviceLocationSource? locationSource;

  /// Traduce coordenadas a ciudad/pais. Inyectable porque el geocodificador
  /// del sistema es canal nativo y en `flutter test` no existe.
  final PlaceResolver? placeResolver;

  final AppUser? user;
  final Future<List<SeedProfile>> Function() onLoadSeedProfiles;
  final MatchService matchService;

  /// Attra Spark tras un match. El diálogo de match del feed no lo ofrecía
  /// mientras que el de "Conexiones" sí: la misma acción se comportaba distinto
  /// según de dónde vinieras.
  final SparkService? sparkService;
  final bool sparkEnabled;
  final ChatService chatService;
  final StoryService? storyService;
  final int attrasBalance;

  /// Cambia (lo incrementa HomeShell al abrir la pestaña Feed) para forzar una
  /// recarga que re-aplica la exclusion (p.ej. tras un match desde Likes).
  final int reloadToken;

  /// Se incrementa desde fuera (pantalla de IA visual) para ACTIVAR el filtro
  /// "Solo parecidos a mi referencia" y recargar. Antes ese botón solo enseñaba
  /// un aviso pidiendo al usuario que buscara el filtro él mismo.
  final int visualSearchToken;

  /// Se conserva la firma anterior, pero los likes no transmiten texto.
  final bool canComment;

  /// Si el usuario es Plus (desbloquea filtros avanzados).
  final bool isPlus;

  /// Rewind del feed: Plus/Premium pueden volver un paso; Pro guarda historial
  /// de la sesion sin limite. Free no puede usarlo.
  final bool canRewind;
  final bool rewindUnlimited;
  final VoidCallback? onOpenUpgrade;

  /// IA visual (Pro + consentimiento + referencia) para ordenar por parecido.
  final AiVisualService? aiVisualService;
  final bool canUseVisualMatch;

  /// Plus/Pro: muestra en el feed quién te ha dado like (badge + realce +
  /// prioridad al frente). Free no lo ve (muro en la pestaña Likes).
  final bool canSeeLikedMe;

  /// Telemetría del embudo + impresiones (opcional; null = no se registra nada).
  final FeedMetricsService? metrics;

  /// Boosts consumibles: lectura de boosts activos + registro de impresiones.
  final BoostService? boostService;

  /// Muestra ad cards nativas en el feed (ya viene resuelto: flag activo Y el
  /// usuario NO es Plus/Pro). Si false, el feed va sin anuncios.
  final bool adsEnabled;

  /// GATE del modo viajes en el feed: el plan sigue siendo de pago (ver
  /// [TravelScope.planKeepsTravel]). Con el plan caducado el viaje no cuenta
  /// (el backend ya publica al usuario en casa) aunque siga marcado como
  /// activo. NO es `canUseTravelMode`: ese mira además los flags remotos, que
  /// el backend no mira, y los dos lados volvían a no coincidir.
  final bool travelPlanActive;

  /// Los entitlements aún no han llegado. Mientras tanto el viaje SÍ cuenta:
  /// el controlador arranca como Free y, sin esto, todo viajero de pago veía un
  /// instante el feed de casa (con su recarga y su refresco de ubicación).
  final bool entitlementsLoading;
  final VoidCallback? onOpenTravel;

  /// El viaje ha caducado (pasó su fecha): quien lo recibe lo apaga en
  /// `users/{uid}` para que la ficha pública vuelva a casa. El feed ya se ha
  /// vuelto a centrar en la ubicación real.
  final Future<void> Function()? onTravelExpired;

  /// Sitúa el destino de un viaje guardado SIN coordenadas (versiones
  /// anteriores). Por defecto solo el dataset offline: pintar el feed no puede
  /// depender de la red. Inyectable para tests.
  final TravelDestinationResolver? travelDestinationResolver;

  /// Ranking inteligente: señales server-side (prefetch) + config remota. Si
  /// null o `rankingConfig.enabled == false`, el feed usa el orden orgánico
  /// base (rollback seguro).
  final RankingSignalsRepository? rankingSignals;
  final RankingConfig rankingConfig;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

/// Resultado de una búsqueda IA del feed (foto de referencia o descripción).
///
/// Antes estas búsquedas devolvían simplemente una lista vacía en TODOS los
/// casos de fallo (motor caído, función sin desplegar, sin red, nadie supera el
/// umbral) y el feed acababa en el estado genérico "No hay más personas por el
/// momento": el usuario no podía saber que tenía un filtro IA vaciándole el
/// feed ni por qué.
enum _AiSearchStatus {
  /// La IA respondió y hay resultados.
  ok,

  /// La IA respondió pero nadie supera el umbral de parecido/encaje.
  noMatches,

  /// La IA respondió y hay resultados, pero NO pudo puntuar a todo el mundo
  /// (cuota de Vertex agotada, motor a medias). El feed vale, pero está
  /// incompleto y hay que decirlo: presentar media respuesta como si fuera la
  /// respuesta entera es engañar a alguien que está pagando por esto.
  partial,

  /// El motor no devolvió ranking (deshabilitado, sin referencia, función no
  /// desplegada, sin red...).
  unavailable,

  /// La llamada lanzó excepción.
  failed,

  /// Hay un filtro IA guardado pero el plan actual ya no lo incluye, así que NO
  /// se ha aplicado (el feed va sin él).
  notEntitled,
}

/// No se ha podido saber a quién excluir (y no hay una lectura anterior con
/// la que cubrirlo): el feed no se pinta. Ver `_load`.
class _ExclusionsUnavailable implements Exception {
  const _ExclusionsUnavailable();

  String get message => 'No hemos podido comprobar a quién ya has visto o '
      'bloqueado, así que no te enseñamos a nadie por si acaso. Reinténtalo en '
      'un momento.';
}

/// Estado de la búsqueda IA de la última carga (null = ninguna pedida).
class _AiSearchState {
  const _AiSearchState({
    required this.byPrompt,
    required this.status,
    this.query = '',
    this.signals = const <String>[],
    this.skipped = 0,
    this.visualOff = false,
  });

  /// true = búsqueda por descripción; false = por foto de referencia.
  final bool byPrompt;
  final _AiSearchStatus status;
  final String query;

  /// Lo que la IA ENTENDIÓ de la descripción ("chico", "alto", "fuerte",
  /// "majo"). Se enseña para que el usuario pueda ver por qué salen esos
  /// perfiles y corregir la frase si se ha entendido otra cosa.
  final List<String> signals;

  /// Cuántos candidatos se quedaron sin analizar. Es el dato que hace creíble
  /// el aviso de "incompleto": sin él sólo se podía decir "no ha podido con
  /// todo el mundo", que suena a excusa.
  final int skipped;

  /// El prompt no se pudo convertir a embedding, así que el orden salió SÓLO de
  /// los datos declarados. NO es lo mismo que "faltan perfiles": aquí están
  /// todos, pero ordenados con media señal. Merece su propio texto.
  final bool visualOff;

  /// Etiqueta corta para el banner del feed.
  String get label => byPrompt
      ? (query.isEmpty ? 'Búsqueda por descripción' : '«$query»')
      : 'Solo parecidos a mi referencia';
}

class _FeedScreenState extends State<FeedScreen> with WidgetsBindingObserver {
  bool _loading = true;
  String? _error;
  List<SeedProfile> _profiles = const <SeedProfile>[];
  int _index = 0;
  Set<String> _excluded = const <String>{};
  Set<String> _likedMeUids = const <String>{};

  /// "Segunda vuelta": cuando se acaba el feed, re-ver los perfiles que pasaste
  /// (dislikes). Se activa desde el estado vacío. `_dislikedUids` se refresca en
  /// cada carga y son SOLO los pases que se pueden reconsiderar
  /// ([FeedExclusions.secondRoundCandidates]): nunca un bloqueo, un match, un
  /// like/Attra ni un reporte del directo.
  bool _secondRound = false;
  Set<String> _dislikedUids = const <String>{};

  /// Última lectura BUENA de las exclusiones (de [_exclusionsUid]). Si una
  /// lectura posterior falla, se cubre con esta en vez de seguir con nadie
  /// excluido: fallar "abierto" enseñaba matches y bloqueados por un bache.
  FeedExclusions? _exclusions;
  String _exclusionsUid = '';

  /// El paywall por el tope diario de likes se ofrece una vez por sesión: no
  /// puede saltar en cada toque.
  bool _likeLimitPaywallShown = false;
  Map<String, ActiveBoost> _activeBoostsByUid = const <String, ActiveBoost>{};
  bool _storiesEnabled = false;

  /// Ya ha llegado el primer evento del stream de historias. Sin esto, entre que
  /// el pool está listo y llegan las historias se pintaba un instante el feed de
  /// PERFILES: justo lo que el muro a ciegas evita.
  bool _storiesLoaded = false;

  /// El flag remoto `storiesEnabled` ya ha contestado. La barrera del "a ciegas"
  /// tiene que esperarlo: mientras el `get()` está en vuelo `_storyWallActive`
  /// es false, y si el pool gana la carrera se pintaba la ficha COMPLETA (bio,
  /// trabajo, estudios, verificación…) de la primera persona.
  bool _storiesFlagResolved = false;

  /// El stream de historias está CAÍDO, que no es lo mismo que "nadie ha
  /// publicado": un error termina la suscripción de Firestore, así que sin
  /// reintento Discover se quedaba vacío el resto de la sesión mientras el
  /// estado vacío mentía sobre la causa.
  bool _storiesUnavailable = false;
  int _storiesRetries = 0;
  Timer? _storiesRetryTimer;

  /// Reintento de la LECTURA del flag remoto. Un fallo ahí apaga el muro, y
  /// apagar el muro es enseñar la ficha completa de la gente: no puede quedarse
  /// así el resto de la sesión por un bache de red.
  int _storiesFlagRetries = 0;
  Timer? _storiesFlagRetryTimer;

  // Stories vivas agrupadas por dueño: es lo que decide QUIÉN entra en el muro
  // y cuántas hojas tiene su pila.
  Map<String, List<Story>> _storiesByOwner = const <String, List<Story>>{};

  /// Pool YA filtrado y ordenado por el pipeline completo (filtros duros,
  /// ranking orgánico, Boost, modo viaje, Slow Dating, IA, "te dio like").
  ///
  /// Se guarda aparte de [_profiles] porque Discover ya no muestra perfiles
  /// sino HISTORIAS: [_profiles] es este pool cruzado con quien tiene alguna
  /// historia viva. Al llegar historias nuevas por el stream basta con volver a
  /// cruzar, sin repetir todo el pipeline (que hace lecturas de red).
  List<SeedProfile> _rankedPool = const <SeedProfile>[];

  /// Uids ya decididos en esta sesión (like, pase, Attra o "vistas todas sus
  /// historias"). El muro se recompone con CADA snapshot del stream global de
  /// historias y, sin esta memoria, el índice caía a 0 y volvía a enseñar —y a
  /// dejar swipear otra vez— a quien ya se había decidido.
  final Set<String> _consumed = <String>{};

  /// Último perfil por el que se ha contado impresión. La recomposición del muro
  /// es constante (basta con que alguien, en cualquier parte, vea una historia):
  /// sin esta guarda cada snapshot mandaba otra llamada de impresión de Boost
  /// por red para el mismo perfil.
  String _impressedUid = '';

  StreamSubscription<Map<String, List<Story>>>? _storiesSub;
  Timer? _storiesTimeout;
  // Stories ya vistas (por id) en esta sesión: la pila del muro se atenúa pero
  // se puede reabrir cuantas veces se quiera.
  final Set<String> _seenStoryIds = <String>{};

  /// Puente con el visor a ciegas. El visor NO habla con el backend: le devuelve
  /// las acciones a este estado, que es quien tiene el gate de likes, las
  /// métricas, el rewind y los anuncios. Se crea perezosamente (solo si el muro
  /// llega a abrirse) y vive mientras viva el feed.
  BlindWallController? _blindWall;
  bool _blindViewerOpen = false;

  bool _rewinding = false;

  /// Marcha atrás de esta sesión. La REGLA (qué guarda cada plan, qué se puede
  /// deshacer, qué se le dice al usuario) vive en [RewindState], que es puro y
  /// testeable; aquí solo se guarda el historial y se aplica el resultado.
  ///
  /// El tramo NO se guarda dentro: se recalcula en [_rewindState] desde los
  /// props, porque el plan cambia en caliente (se compra Plus desde el paywall,
  /// o caduca una suscripción con la app abierta) y un tramo congelado en el
  /// `initState` seguiría mandando al paywall a quien acaba de pagar.
  RewindState _rewind = const RewindState();

  /// Filtros que ha ELEGIDO el usuario (arrancan de lo que tiene guardado).
  /// Lo que se aplica es [_appliedFilters]: sin Plus, sin los de Plus.
  FeedFilters _filters = const FeedFilters();

  /// Los filtros tal y como se aplican: sin Plus no cuentan los avanzados.
  /// Se calcula en cada lectura porque el plan cambia en caliente (caduca con
  /// la app abierta, o se compra desde el paywall).
  FeedFilters get _appliedFilters =>
      widget.isPlus ? _filters : _filters.withoutPlus();

  /// Filtros de arranque de [user]: lo guardado en `preferences`. Conserva la
  /// búsqueda IA en curso ([keepAiFrom]): no se guarda y no es del usuario
  /// nuevo ni del viejo, es de esta pantalla.
  static FeedFilters _seedFilters(AppUser? user, {FeedFilters? keepAiFrom}) {
    final FeedFilters seeded = user == null
        ? const FeedFilters()
        : FeedFilters.fromPreferences(
            saved: user.savedFeedFilters,
            maxDistanceKm: user.maxDistanceKm,
            preferredAgeMin: user.preferredAgeMin,
            preferredAgeMax: user.preferredAgeMax,
          );
    if (keepAiFrom == null) return seeded;
    return seeded.copyWith(
      sortByVisualReference: keepAiFrom.sortByVisualReference,
      promptQuery: keepAiFrom.promptQuery,
    );
  }

  /// Plegado de la cabecera al bajar por una ficha (ver [FeedChromeTracker]).
  ///
  /// Se guarda el id de la ficha sobre la que se bajó, no un booleano: al pasar
  /// a la siguiente (like, pase, marcha atrás, recarga…) la cabecera vuelve sola
  /// sin tener que acordarse de resetearla en cada uno de esos caminos.
  final FeedChromeTracker _chromeTracker = FeedChromeTracker();
  String? _chromeHiddenFor;
  String? _chromeTrackedFor;
  bool _chromeHiddenReported = false;

  /// Estado de la búsqueda IA de la última carga. null = no hay ninguna pedida.
  /// Es lo que permite explicar un feed vacío causado por el filtro IA en vez
  /// de soltar el genérico "No hay más personas por el momento".
  _AiSearchState? _aiSearch;

  // Ubicación del dispositivo como RESPALDO mientras la escritura en
  // `users/{uid}` no ha vuelto: así la distancia del feed siempre tiene un "yo"
  // con el que trabajar.
  //
  // Solo se adopta una lectura que se haya GUARDADO (o cuando no había ninguna
  // coordenada). Si no, el feed se filtraba desde un punto que `discovery/{uid}`
  // no publica: dabas likes a gente que, con su radio, no te podía ver. Peor aún
  // con una lectura que la política acababa de rechazar por ser un retroceso
  // (`cacheOlderThanStored`), que además ganaba al documento el resto de la sesión.
  double? _deviceLat;
  double? _deviceLng;

  /// Aviso de ubicación que se está enseñando (permiso denegado, localización
  /// apagada, ubicación rancia que no se puede refrescar). Antes esto no existía:
  /// `_ensureDeviceLocation` se tragaba cualquier fallo y el usuario veía gente
  /// de otra ciudad sin ninguna explicación.
  LocationNotice _locationNotice = LocationNotice.none;

  /// True mientras hay un refresco de ubicación pedido a mano (para el botón).
  bool _locationRefreshing = false;

  /// Coordenadas con las que se filtró la última carga del feed. Sirven para no
  /// recargar cuando la ubicación nueva no cambiaría a quién ves.
  double? _loadedLat;
  double? _loadedLng;

  /// Contador de cargas: solo la ÚLTIMA puede pintar su resultado (ver [_load]).
  int _loadGeneration = 0;

  /// La carga actual ha tenido que ignorar el PAÍS declarado para no quedarse
  /// vacía (ver el respaldo de `_load`). Se cuenta al usuario: un feed con gente
  /// de otro país, sin explicación, parece un error.
  bool _countryFallback = false;

  /// La carga actual se ha quedado vacía en casa y se ha rellenado con perfiles
  /// de MUESTRA (semillas) de cualquier país (ver `FeedFilter.sampleProfiles`).
  /// Se dice en un banner: son perfiles de ejemplo y no son de tu zona.
  bool _sampleFallback = false;

  /// Viajando no había nadie en el radio del destino y se ha ampliado una vez
  /// a [TravelScope.widenedRadiusKm]. Se cuenta en un banner.
  bool _travelWidened = false;

  /// Ya se ha avisado (y pedido apagar) un viaje caducado en esta sesión.
  bool _travelExpiryHandled = false;

  /// Resolutor por defecto (solo dataset offline) para viajes sin centro.
  TravelDestinationResolver? _offlineTravelResolver;

  /// ¿Cuenta el viaje para el feed de [w]? Viaje vigente Y plan de pago
  /// (o entitlements aún cargando). Ver [TravelScope.isTravelEffective].
  static bool _travelEffectiveFor(FeedScreen w) =>
      TravelScope.isTravelEffective(
        w.user,
        travelAllowed: w.travelPlanActive || w.entitlementsLoading,
      );

  bool get _travelEffective => _travelEffectiveFor(widget);

  /// Destino de [w] para detectar un cambio de destino sin cambio de estado.
  static String _travelKeyOf(FeedScreen w) {
    final AppUser? u = w.user;
    if (u == null) return '';
    return '${u.travelIso2}|${u.travelCity}|${u.travelLat}|${u.travelLng}';
  }

  /// Lat efectiva del usuario: la del dispositivo si la acabamos de leer y aún
  /// no ha vuelto del backend, y si no la guardada.
  ///
  /// El orden importa: la lectura de esta sesión es MÁS reciente que la del
  /// documento, y con el orden contrario un refresco no se notaba en el feed
  /// hasta que Firestore devolvía el usuario recargado.
  double? get _effectiveLat => widget.user?.useLocationForMatching == false
      ? null
      : _deviceLat ?? widget.user?.latitude;
  double? get _effectiveLng => widget.user?.useLocationForMatching == false
      ? null
      : _deviceLng ?? widget.user?.longitude;

  /// Refresco de ubicación. La DECISIÓN (¿toca? ¿está rancia? ¿hay permiso?)
  /// vive en [LocationRefreshPolicy], que es lógica pura y testeable; aquí solo
  /// se engancha.
  late final LocationRefreshService _locationService = LocationRefreshService(
    source: widget.locationSource ?? const GeolocatorLocationSource(),
    // Inyectable para los tests: el geocodificador es canal nativo.
    placeResolver: widget.placeResolver ?? const PlatformPlaceResolver(),
    persist: ({
      required double latitude,
      required double longitude,
      required DateTime fixedAt,
      String? permissionStatus,
      bool? permissionGranted,
      ResolvedPlace? place,
    }) async {
      final PersistDeviceLocation? save = widget.onDeviceLocation;
      // Sin nadie que persista, la ubicación NO se ha guardado ni se ha
      // republicado en discovery: fingir lo contrario haría que el servicio diera
      // por fresca una ubicación que sigue siendo la vieja.
      if (save == null) {
        throw StateError('feed sin onDeviceLocation: no se puede guardar');
      }
      await save(
        latitude: latitude,
        longitude: longitude,
        fixedAt: fixedAt,
        permissionStatus: permissionStatus,
        permissionGranted: permissionGranted,
        place: place,
      );
    },
  );

  /// Cuándo dejó la app de estar delante. Un rato largo en el fondo es la señal
  /// de viaje más fiable que tenemos: el reloj a secas dejaba fuera cualquier
  /// trayecto de menos de 4 h (Valencia→Madrid en AVE son 1 h 50 min).
  DateTime? _backgroundSince;

  @override
  void initState() {
    super.initState();
    // El ciclo de vida se observa aquí y no en HomeShell porque el feed vive
    // dentro de un IndexedStack: sigue montado con cualquier pestaña delante, así
    // que recibe `resumed` aunque el usuario vuelva a la app en Chats.
    WidgetsBinding.instance.addObserver(this);
    // Los filtros arrancan de lo guardado (radio y edad del onboarding o del
    // último cambio): antes arrancaban siempre vacíos y el feed aplicaba un
    // radio que la pantalla de filtros no enseñaba.
    _filters = _seedFilters(widget.user);
    _load();
    _loadStoriesFlag();
    // Un viaje que caducó con la app cerrada: el feed ya vuelve a casa (el
    // viaje no está vigente), pero hay que mirar dónde está de verdad antes de
    // que la ficha se republique en la ciudad de la que se fue.
    final bool expired = _checkTravelExpired();
    _refreshLocation(expired
        ? LocationRefreshTrigger.travelEnded
        : LocationRefreshTrigger.appStart);
  }

  /// Si el viaje ha caducado (sigue marcado como activo pero pasó su fecha),
  /// avisa UNA vez y pide apagarlo en `users/{uid}`. Devuelve true si lo ha
  /// manejado ahora.
  ///
  /// Antes nada lo apagaba: `isTraveling` ya daba false, pero el documento
  /// seguía con `active: true` y el refresco de "fin de viaje" solo saltaba al
  /// apagarlo a mano, así que la ficha podía seguir en el destino.
  bool _checkTravelExpired() {
    final AppUser? user = widget.user;
    if (_travelExpiryHandled || user == null || !user.travelExpired) {
      return false;
    }
    _travelExpiryHandled = true;
    final String where = user.travelCity.trim().isNotEmpty
        ? user.travelCity.trim()
        : user.travelCountry.trim();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(where.isEmpty
            ? 'Tu viaje ha terminado: vuelves a ver gente de tu zona.'
            : 'Tu viaje a $where ha terminado: vuelves a ver gente de tu zona.'),
      ));
    });
    final Future<void> Function()? expire = widget.onTravelExpired;
    if (expire != null) {
      unawaited(expire().catchError((Object error) {
        if (kDebugMode) debugPrint('[Attra][Viajes] no se pudo apagar: $error');
      }));
    }
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // `paused`/`hidden` = la app dejó de estar delante de verdad. `inactive` no
    // cuenta: en iOS salta por cualquier interrupción de un segundo.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgroundSince ??= DateTime.now();
      return;
    }
    // Quien viaja abre la app AL LLEGAR: si solo se mirara la ubicación al
    // arrancar, un proceso que lleva días vivo nunca se enteraría del viaje.
    // La tormenta de llamadas la corta el cooldown de la política (`resumed`
    // salta cada vez que se vuelve de otra app).
    if (state == AppLifecycleState.resumed) {
      final DateTime? since = _backgroundSince;
      _backgroundSince = null;
      // El viaje puede caducar con el proceso vivo (la app en el fondo días):
      // ni hay arranque ni cambia el usuario, así que es aquí donde se nota.
      if (_checkTravelExpired()) {
        _refreshLocation(LocationRefreshTrigger.travelEnded);
        _load();
        return;
      }
      _refreshLocation(
        LocationRefreshTrigger.appResume,
        // Cuánto ha estado la app fuera: con media hora o más, la política deja
        // de creerse una ubicación de hace 2 h (es el trayecto en tren que no se
        // detectaba de ninguna manera).
        awayFor: since == null ? null : DateTime.now().difference(since),
      );
    }
  }

  /// Refresca la ubicación si la política dice que toca, la guarda (lo que
  /// republica `discovery/{uid}`) y recarga el feed si las coordenadas cambiaron.
  ///
  /// Best-effort para el usuario, pero NO silencioso: lo que no se puede
  /// arreglar solo (permiso denegado, localización apagada, ubicación rancia que
  /// no se consigue refrescar) acaba en [_locationNotice].
  /// Devuelve true si el refresco ha acabado recargando el feed (para que quien
  /// llama no lo cargue otra vez).
  Future<bool> _refreshLocation(
    LocationRefreshTrigger trigger, {
    Duration? awayFor,
  }) async {
    final AppUser? user = widget.user;
    if (user == null || !user.useLocationForMatching) return false;
    if (trigger == LocationRefreshTrigger.manual) {
      setState(() => _locationRefreshing = true);
    }
    bool reloaded = false;
    try {
      final LocationRefreshOutcome outcome = await _locationService.refresh(
        stored: user.storedLocation,
        trigger: trigger,
        awayFor: awayFor,
        // Umbral de escritura acorde con el radio del feed: con "Distancia
        // máxima" en 2 km, no guardar un movimiento de 9 km dejaba al usuario
        // likeando a vecinos que, con su radio, no le podían ver. Es el MISMO
        // umbral con el que se decide recargar ([_feedWouldChangeWith]).
        moveThresholdKm:
            LocationRefreshPolicy.moveThresholdForRadius(_effectiveRadiusKm),
        // El modo viaje NO se puede pisar: la política evita gastar GPS cuando el
        // feed está anclado al destino, y el backend sigue siendo quien decide
        // que viajando no se publican las coordenadas reales. Con el plan
        // caducado el viaje ya no cuenta y la ubicación real vuelve a importar.
        travelActive: _travelEffective,
      );
      if (!mounted) return false;

      final LocationFix? fix = outcome.fix;
      // Solo se adopta como "yo" una lectura que YA está guardada (o si no había
      // coordenadas de ninguna clase): así el punto desde el que filtras es el
      // mismo que `discovery/{uid}` publica y la visibilidad es simétrica.
      final bool adopt = fix != null &&
          (outcome.persisted || !user.storedLocation.hasCoordinates);
      final bool needsReload = adopt && _feedWouldChangeWith(fix);
      setState(() {
        _locationRefreshing = false;
        if (adopt) {
          _deviceLat = fix.latitude;
          _deviceLng = fix.longitude;
        }
        // Con otro intento ya en curso no hay información nueva que enseñar:
        // sobrescribir el aviso solo lo haría parpadear. Una ronda frenada por el
        // cooldown SÍ trae información (permiso y frescura), y si la ubicación
        // sigue rancia el usuario merece verlo y poder forzarlo.
        if (outcome.reason != LocationRefreshReason.inFlight) {
          _locationNotice = outcome.notice;
        }
      });

      // Solo se recarga el feed si el "yo" cambió: `_load()` hace lecturas de red
      // y el resultado sería idéntico con las mismas coordenadas.
      if (needsReload) {
        reloaded = true;
        await _load();
      }
    } catch (error) {
      // La ubicación es best-effort para el feed: un fallo del canal nativo no
      // puede tumbar la pantalla (ni dejar un error asíncrono suelto en
      // `initState`). Lo que el usuario tiene que saber ya está en el aviso.
      if (kDebugMode) {
        debugPrint('[Attra][Ubicación] refresco fallido: $error');
      }
    } finally {
      // En un `finally` a propósito: si el intento falla o se queda sin
      // completar, el aviso se quedaba con el spinner puesto y `onTap` en null,
      // es decir, sin ninguna forma de reintentarlo.
      if (mounted && _locationRefreshing) {
        setState(() => _locationRefreshing = false);
      }
    }
    return reloaded;
  }

  /// Radio (km) con el que el feed está midiendo distancias ahora mismo.
  double get _effectiveRadiusKm => (_filters.maxDistanceKm ??
          widget.user?.maxDistanceKm ??
          FeedFilter.defaultRadiusKm)
      .toDouble();

  /// ¿Cambiaría el feed si se recargara con esta lectura?
  ///
  /// Evita una segunda carga (con sus lecturas de red) en cada arranque: lo
  /// normal es que el fix confirme el sitio donde el feed ya te estaba situando.
  ///
  /// El umbral es el mismo con el que se decide GUARDAR
  /// ([LocationRefreshPolicy.moveThresholdForRadius]): antes este era un 10 km
  /// fijo y, con radio 10 km, un movimiento de 8 km se guardaba y se publicaba
  /// pero el mazo seguía filtrado desde el punto viejo. `_load()` es
  /// DESTRUCTIVO (vacía el mazo, vuelve a la primera carta y borra el historial
  /// de rewind), por eso el umbral nunca baja de 1 km (las coordenadas públicas
  /// se redondean a ~1,1 km) y los refrescos solo llegan en arranque, vuelta
  /// del fondo o a mano.
  bool _feedWouldChangeWith(LocationFix fix) {
    // Viajando el feed se mide desde el destino, no desde la ubicación real:
    // recargar por una coordenada nueva no cambiaría ni un perfil.
    if (_travelEffective) return false;
    final double? lat = _loadedLat;
    final double? lng = _loadedLng;
    // El feed se cargó SIN ubicación: pasa de filtrar por país a filtrar por
    // radio, así que sí cambia.
    if (lat == null || lng == null) return true;
    return LocationRefreshPolicy.distanceKm(
            lat, lng, fix.latitude, fix.longitude) >=
        LocationRefreshPolicy.moveThresholdForRadius(_effectiveRadiusKm);
  }

  /// Recarga que pide el usuario desde un estado vacío. Además de volver a
  /// consultar el feed, vuelve a mirar dónde está: un feed vacío por estar
  /// publicado en la ciudad de la que te mudaste se ve EXACTAMENTE igual que un
  /// feed vacío de verdad, y antes la única salida era el modo viaje a mano.
  ///
  /// En serie y no en paralelo: lanzados a la vez, el refresco leía las
  /// coordenadas de la carga ANTERIOR y disparaba un segundo `_load()` solapado
  /// con el primero.
  Future<void> _reloadFeed() async {
    final bool reloaded =
        await _refreshLocation(LocationRefreshTrigger.feedReload);
    if (!reloaded && mounted) await _load();
  }

  /// Abre el diálogo del sistema (o los ajustes del sistema si ya está bloqueado)
  /// desde el aviso del feed. Es un gesto EXPLÍCITO del usuario sobre un texto
  /// que explica para qué se usa la ubicación: pedir el permiso al abrir el feed,
  /// sin contexto, es justo lo que iOS penaliza en revisión.
  Future<void> _onLocationNoticeTap() async {
    if (_locationNotice == LocationNotice.permissionBlocked ||
        _locationNotice == LocationNotice.serviceDisabled) {
      try {
        if (_locationNotice == LocationNotice.serviceDisabled) {
          await Geolocator.openLocationSettings();
        } else {
          await Geolocator.openAppSettings();
        }
      } catch (_) {/* sin ajustes que abrir: el aviso sigue ahí */}
      return;
    }
    await _refreshLocation(LocationRefreshTrigger.manual);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Vuelca impresiones pendientes (no perder telemetría al cerrar).
    widget.metrics?.flush();
    _storiesSub?.cancel();
    _storiesTimeout?.cancel();
    _storiesRetryTimer?.cancel();
    _storiesFlagRetryTimer?.cancel();
    _blindWall?.dispose();
    super.dispose();
  }

  /// Umbral de parecido (similitud coseno) de RESPALDO.
  ///
  /// El bueno lo manda el BACKEND con el ranking (`VisualRanking.threshold`),
  /// porque el corte y el preprocesado son la misma decisión: al cambiar el
  /// pipeline los cosenos cambian de escala y un corte de la versión anterior
  /// deja de significar nada. Teniéndolo aquí hacía falta desplegar la app para
  /// recalibrar — y por eso no se recalibró nunca. Esto sólo se usa si el
  /// backend es antiguo y no manda el campo.
  static const double _kVisualThreshold = 0.55;

  /// FILTRA el feed dejando SOLO los que se parecen a la foto de referencia
  /// (>= [_kVisualThreshold]), ordenados de más a menos parecido.
  ///
  /// Si el motor no esta disponible, devuelve una lista vacia. Al aplicar el
  /// filtro visual es peor mostrar el feed organico como falso positivo. Ahora
  /// devuelve TAMBIÉN el motivo, para que el estado vacío pueda explicarlo.
  Future<({List<SeedProfile> profiles, _AiSearchStatus status, int skipped})>
      _sortByVisualReference(List<SeedProfile> profiles) async {
    // Sin candidatos previos la culpa no es de la IA (son los otros filtros).
    if (profiles.isEmpty) {
      return (profiles: profiles, status: _AiSearchStatus.ok, skipped: 0);
    }
    try {
      final VisualRanking result = await widget.aiVisualService!
          .getVisualMatches(profiles.map((SeedProfile p) => p.id).toList());
      final List<VisualMatch> ranking = result.matches;
      // Motor no disponible (Vertex deshabilitado / sin referencia): sin falsos
      // positivos.
      if (ranking.isEmpty) {
        return (
          profiles: const <SeedProfile>[],
          status: _AiSearchStatus.unavailable,
          skipped: result.skipped,
        );
      }

      if (kDebugMode) {
        for (final VisualMatch m in ranking) {
          debugPrint('[IA visual] ${m.uid}: ${m.score.toStringAsFixed(3)}');
        }
      }

      final Map<String, SeedProfile> byId = <String, SeedProfile>{
        for (final SeedProfile p in profiles) p.id: p,
      };
      // Solo los que superan el umbral, en orden de parecido (desc).
      final double threshold = result.threshold ?? _kVisualThreshold;
      final List<SeedProfile> matches = <SeedProfile>[
        for (final VisualMatch m in ranking)
          if (m.score >= threshold && byId.containsKey(m.uid)) byId[m.uid]!,
      ];
      // Lista vacía: sólo se puede decir "nadie encaja" si se ha mirado a
      // TODO EL MUNDO. Antes se devolvía `noMatches` sin mirar `complete`, así
      // que el caso peor —la IA se dejó gente sin puntuar y ninguno de los que
      // sí miró pasó el umbral— le afirmaba al usuario que nadie se parece a su
      // foto, y encima sin el botón de reintentar (que sólo sale con `partial`).
      // El `case partial` del estado vacío era literalmente inalcanzable.
      if (matches.isEmpty) {
        return (
          profiles: matches,
          status: result.complete
              ? _AiSearchStatus.noMatches
              : _AiSearchStatus.partial,
          skipped: result.skipped,
        );
      }
      // Hay resultados pero el motor se dejó gente sin puntuar: se avisa en vez
      // de hacer pasar media respuesta por la respuesta entera.
      return (
        profiles: matches,
        status: result.complete ? _AiSearchStatus.ok : _AiSearchStatus.partial,
        skipped: result.skipped,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[IA visual] error al ordenar: $e');
      }
      return (
        profiles: const <SeedProfile>[],
        status: _AiSearchStatus.failed,
        skipped: 0,
      );
    }
  }

  /// Umbral mínimo de encaje para la búsqueda por prompt, de RESPALDO.
  ///
  /// Lo manda el backend (`PromptRanking.threshold`) y hoy vale 0: el filtro por
  /// lo que el usuario escribió (veto de género, suelo de datos, exclusión de
  /// quien no se pudo mirar) ya se aplica allí. Este 0.5 era un SEGUNDO filtro
  /// sin calibrar sobre el score combinado, y como la parte visual aporta ~0.33
  /// casi constante, el corte caía justo en "no se sabe nada": dejaba pasar a
  /// quien no declaraba nada y tumbaba a quien encajaba de verdad pero tenía una
  /// foto que puntuaba flojo. Sólo se usa si el backend es antiguo.
  static const double _kPromptThreshold = 0.5;

  /// FILTRA el feed dejando SOLO los que encajan con la descripción (prompt),
  /// ordenados por encaje. Si el motor no está disponible, devuelve vacío (mejor
  /// que mostrar falsos positivos) junto con el motivo, para poder explicárselo
  /// al usuario en vez de dejarle un feed en blanco.
  Future<
      ({
        List<SeedProfile> profiles,
        _AiSearchStatus status,
        int skipped,
        List<String> signals,
        bool visualOff
      })> _sortByPrompt(List<SeedProfile> profiles) async {
    if (profiles.isEmpty) {
      return (
        profiles: profiles,
        status: _AiSearchStatus.ok,
        skipped: 0,
        signals: const <String>[],
        visualOff: false,
      );
    }
    try {
      final PromptRanking result = await widget.aiVisualService!
          .getPromptMatches(_filters.promptQuery.trim(),
              profiles.map((SeedProfile p) => p.id).toList());
      final List<PromptMatch> ranking = result.matches;
      if (ranking.isEmpty) {
        return (
          profiles: const <SeedProfile>[],
          status: _AiSearchStatus.unavailable,
          skipped: result.skipped,
          signals: result.signals,
          visualOff: result.visualDisabled,
        );
      }
      final Map<String, SeedProfile> byId = <String, SeedProfile>{
        for (final SeedProfile p in profiles) p.id: p,
      };
      final double threshold = result.threshold ?? _kPromptThreshold;
      final List<SeedProfile> matches = <SeedProfile>[
        for (final PromptMatch m in ranking)
          if (m.score >= threshold && byId.containsKey(m.uid)) byId[m.uid]!,
      ];
      // Igual que arriba: sin haber mirado a todos no se puede afirmar que
      // nadie encaje con lo que el usuario ha escrito.
      if (matches.isEmpty) {
        return (
          profiles: matches,
          status: result.complete
              ? _AiSearchStatus.noMatches
              : _AiSearchStatus.partial,
          skipped: result.skipped,
          signals: result.signals,
          visualOff: result.visualDisabled,
        );
      }
      // `visualDisabled` también cuenta como incompleto: sin el embedding del
      // prompt el orden sale sólo de los datos declarados, que es bastante peor
      // y el usuario tiene que saberlo. Va dentro de `complete` (lo mete el
      // backend), no hace falta mirarlo aparte.
      return (
        profiles: matches,
        status: result.complete ? _AiSearchStatus.ok : _AiSearchStatus.partial,
        skipped: result.skipped,
        signals: result.signals,
        visualOff: result.visualDisabled,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[IA prompt] error: $e');
      return (
        profiles: const <SeedProfile>[],
        status: _AiSearchStatus.failed,
        skipped: 0,
        signals: const <String>[],
        visualOff: false,
      );
    }
  }

  /// Origen del feed para el viaje de esta carga, o null si no se viaja (o el
  /// viaje no cuenta). Un viaje guardado SIN centro (versiones anteriores) se
  /// sitúa al vuelo con el dataset offline, sin esperar a que la sesión lo
  /// repare: así la primera carga ya es la buena.
  Future<FeedOrigin?> _travelOrigin() async {
    final AppUser? user = widget.user;
    if (user == null || !_travelEffective) return null;
    ({double lat, double lng})? center;
    if (!user.hasTravelOrigin && user.travelCity.trim().isNotEmpty) {
      final TravelDestinationResolver resolver = widget
              .travelDestinationResolver ??
          (_offlineTravelResolver ??= buildOfflineTravelDestinationResolver());
      try {
        final TravelDestination? hit = await resolver.resolve(
          iso2: user.travelIso2,
          city: user.travelCity,
          countryName: user.travelCountry,
        );
        if (hit != null) center = (lat: hit.latitude, lng: hit.longitude);
      } catch (_) {/* sin centro: el viaje se queda a nivel de país */}
    }
    return TravelScope.resolve(
      user,
      travelAllowed: true,
      filterMaxKm: _filters.maxDistanceKm,
      fallbackCenter: center,
    );
  }

  /// Muro de historias activo.
  ///
  /// Con `storiesEnabled` APAGADO (que es el default) Discover sigue siendo el
  /// feed de perfiles de toda la vida. Si el muro se aplicara igualmente, la
  /// pantalla estaría vacía para todo el mundo hasta que alguien encendiera el
  /// flag: el rediseño no puede depender de una bandera remota para que la app
  /// tenga un Discover usable.
  bool get _storyWallActive => _storiesEnabled && widget.storyService != null;

  Future<void> _loadStoriesFlag() async {
    final StoryService? svc = widget.storyService;
    if (svc == null) {
      // Sin servicio no hay muro posible y no hay nada que reintentar.
      if (!mounted) return;
      setState(() {
        _storiesFlagResolved = true;
        _applyStoryWall();
      });
      _afterWallChanged();
      return;
    }
    bool enabled;
    try {
      // Con timeout: la barrera del "a ciegas" espera a este flag, así que un
      // `get()` que tarda en volver (arranque en frío, red mala) dejaría
      // Discover en el esqueleto. Agotarlo cuenta como fallo, no como "apagado".
      enabled = await svc.storiesEnabled().timeout(const Duration(seconds: 6));
    } catch (_) {
      // No se ha podido leer el flag, que NO es lo mismo que estar apagado. Se
      // sigue pintando el feed de perfiles (el default, para no dejar Discover
      // en el esqueleto sin red), pero se reintenta con espera creciente igual
      // que el stream de historias: antes un solo bache dejaba el muro apagado
      // el resto de la sesión, enseñando la ficha completa de cada persona.
      if (!mounted) return;
      setState(() {
        _storiesFlagResolved = true;
        _applyStoryWall();
      });
      _afterWallChanged();
      _scheduleStoriesFlagRetry();
      return;
    }
    if (!mounted) return;
    _storiesFlagRetries = 0;
    setState(() {
      _storiesEnabled = enabled;
      _storiesFlagResolved = true;
      // El flag llega DESPUÉS de la primera carga: hay que rehacer el muro o el
      // pool ya cargado se quedaría pintado como feed de perfiles.
      _applyStoryWall();
    });
    _afterWallChanged();
    if (enabled) _bindStories();
  }

  /// Reintento con espera creciente (2, 4, 8, 16 y 32 s) de la LECTURA del flag.
  void _scheduleStoriesFlagRetry() {
    _storiesFlagRetryTimer?.cancel();
    _storiesFlagRetries = (_storiesFlagRetries + 1).clamp(1, 5);
    _storiesFlagRetryTimer =
        Timer(Duration(seconds: 1 << _storiesFlagRetries), () {
      if (mounted && !_storiesEnabled) _loadStoriesFlag();
    });
  }

  /// Escucha las historias vivas agrupadas por dueño: es lo que define el muro
  /// (quién aparece) y el grosor de cada pila (cuántas tiene).
  void _bindStories() {
    final StoryService? svc = widget.storyService;
    final String myUid = widget.user?.uid ?? '';
    if (svc == null) return;
    _storiesSub?.cancel();
    // TODAS las historias vivas de cada persona, no solo la más reciente:
    // `observeLiveStories` colapsa a una por dueño porque nació con el límite
    // de una historia por usuario, y el muro necesita apilarlas y pasarlas una
    // a una en el visor.
    // Red de seguridad: si el stream no contesta (sin red, reglas, permisos),
    // el muro se marca como "cargado" igualmente. Sin esto Discover se quedaba
    // en el esqueleto para siempre y no había forma de saber que estaba roto.
    _storiesTimeout?.cancel();
    _storiesTimeout = Timer(const Duration(seconds: 8), () {
      if (mounted && !_storiesLoaded) setState(() => _storiesLoaded = true);
    });
    _storiesRetryTimer?.cancel();
    _storiesSub = svc
        .observeLiveStoriesByOwner(
      excludeUid: myUid,
      // Prefiltro barato, NO la red de seguridad: la suscripción se abre una vez
      // y se queda con el `_excluded` de ese instante (vacío mientras `_load`
      // hace sus lecturas), y `_load` lo reemplaza además por otro Set. El
      // filtro que de verdad manda es el de `_applyStoryWall`.
      excludedOwners: _excluded,
    )
        .listen(
      (Map<String, List<Story>> byOwner) {
        if (!mounted) return;
        _storiesTimeout?.cancel();
        _storiesRetries = 0;
        setState(() {
          _storiesByOwner = byOwner;
          _storiesLoaded = true;
          _storiesUnavailable = false;
          // Alguien acaba de publicar (o se le caducó): el muro se rehace sin
          // volver a pedir el pool, que cuesta varias lecturas de red.
          _applyStoryWall();
        });
        _afterWallChanged();
      },
      onError: (Object _) {
        // Un error TERMINA la suscripción de Firestore. Antes esto se trataba
        // como definitivo (solo `_storiesLoaded = true`) y un fallo pasajero
        // —token que se refresca, `resource-exhausted`, un bache de red— dejaba
        // Discover vacío hasta reiniciar la app, porque nada volvía a llamar a
        // `_bindStories`. Ahora se reintenta con espera creciente y el estado
        // vacío dice la verdad.
        _storiesTimeout?.cancel();
        _storiesSub?.cancel();
        _storiesSub = null;
        if (!mounted) return;
        setState(() {
          _storiesLoaded = true;
          _storiesUnavailable = true;
        });
        _scheduleStoriesRetry();
      },
    );
  }

  /// Reintento con espera creciente (2, 4, 8, 16 y 32 s) de la suscripción de
  /// historias. La cuenta se reinicia con el primer snapshot bueno.
  void _scheduleStoriesRetry() {
    _storiesRetryTimer?.cancel();
    _storiesRetries = (_storiesRetries + 1).clamp(1, 5);
    final Duration wait = Duration(seconds: 1 << _storiesRetries);
    _storiesRetryTimer = Timer(wait, () {
      if (mounted && _storyWallActive && _storiesSub == null) _bindStories();
    });
  }

  /// Recarga el muro ENTERO: pool y suscripción de historias. El botón de
  /// "Recargar" solo llamaba a `_load()`, que no resuscribe el stream, así que
  /// con el stream caído se podía pulsar indefinidamente sin que cambiara nada.
  void _reloadWall() {
    if (_storyWallActive && _storiesSub == null) _bindStories();
    _load();
  }

  /// Cierra un recálculo del muro hecho FUERA de `_load`: precarga la siguiente
  /// portada y cuenta la impresión de quien queda a la vista.
  ///
  /// `_load` solo puede contar la impresión de lo que ya hay pintado, y con el
  /// muro activo no hay nadie hasta que llega el primer snapshot de historias:
  /// la impresión del perfil en cabeza —que es justo donde el Boost pagado
  /// coloca a quien lo compró— no se registraba nunca.
  void _afterWallChanged() {
    _precacheNext();
    _recordCurrentImpression();
  }

  /// True si TODAS las historias vivas de [ownerUid] ya se han visto (la pila se
  /// atenúa, pero se puede reabrir sin límite).
  bool _ownerStoriesSeen(String ownerUid) {
    final List<Story>? stories = _storiesByOwner[ownerUid];
    if (stories == null || stories.isEmpty) return false;
    return stories.every((Story s) => _seenStoryIds.contains(s.storyId));
  }

  /// Marca historias como vistas y avisa al backend (contador de vistas).
  ///
  /// El repintado va POST-FRAME porque esto lo llama el visor mientras se está
  /// construyendo: un setState en ese momento revienta con "called during
  /// build".
  void _markStoriesSeen(List<Story> stories) {
    bool changed = false;
    for (final Story s in stories) {
      if (_seenStoryIds.add(s.storyId)) {
        changed = true;
        widget.storyService?.viewStory(s.storyId).catchError((_) {});
      }
    }
    if (!changed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  /// Persona que el visor a ciegas debe estar enseñando: la del índice actual
  /// del feed. Solo nombre, edad e historias; el resto es la recompensa.
  BlindWallPerson? get _currentBlindPerson {
    if (_index < 0 || _index >= _profiles.length) return null;
    final SeedProfile profile = _profiles[_index];
    final List<Story> stories = _storiesByOwner[profile.id] ?? const <Story>[];
    if (stories.isEmpty) return null;
    return BlindWallPerson(
      uid: profile.id,
      displayName: profile.displayName,
      age: profile.age,
      stories: stories,
    );
  }

  /// Vuelca el estado del feed al visor. Se llama post-frame en cada build: el
  /// controlador ignora los volcados que no cambian nada.
  void _syncBlindWall() {
    final BlindWallController? wall = _blindWall;
    if (wall == null) return;
    final BlindWallPerson? person = _currentBlindPerson;
    wall.sync(
      person: person,
      // El visor se cierra solo cuando toca anuncio intercalado o cuando se
      // acaba el muro: son estados del FEED, no del visor.
      shouldClose: _pendingAd || person == null,
      // La marcha atrás también es estado del feed: el visor pinta el botón con
      // esto y no lleva historial propio.
      rewind: _rewindState,
    );
  }

  void _openBlindViewer() {
    if (_blindViewerOpen || _currentBlindPerson == null) return;
    final BlindWallController wall = _blindWall ??= BlindWallController(
      beforeLike: () async => !await _pendingBlocks(isAttra: false),
      onLike: () async {
        final SeedProfile? p = _profileAtIndex();
        if (p != null) await _onLikeProfile(p);
      },
      onPass: () async {
        final SeedProfile? p = _profileAtIndex();
        if (p != null) await _onPass(p);
      },
      onSuperAttra: () async {
        final SeedProfile? p = _profileAtIndex();
        if (p != null) await _onSuperAttra(p);
      },
      // Ver todas sus historias no es ni like ni pase: solo avanza (y cuenta la
      // impresión, igual que pasar de tarjeta).
      onSkip: _advance,
      onStoriesSeen: _markStoriesSeen,
      // Marcha atrás: MISMO método que el botón de la tarjeta del feed. El visor
      // no puede tener su propio historial ni su propio gate de plan, o serían
      // dos verdades distintas sobre lo mismo.
      onRewind: _onRewind,
      onSafety: (Story story) async {
        final SeedProfile? p = _profileAtIndex();
        if (p != null && p.id == story.ownerUid) {
          await _openSafetyMenu(p, storyId: story.storyId);
        }
      },
    );
    wall.sync(
      person: _currentBlindPerson,
      shouldClose: false,
      rewind: _rewindState,
    );
    _blindViewerOpen = true;
    // Fundido corto en vez del deslizamiento de página: el visor es Discover a
    // pantalla completa, no otra pantalla a la que "se navega".
    Navigator.of(context)
        .push(PageRouteBuilder<void>(
          opaque: true,
          transitionDuration: const Duration(milliseconds: 160),
          pageBuilder: (_, __, ___) => BlindStoryViewerScreen(controller: wall),
          transitionsBuilder:
              (_, Animation<double> animation, __, Widget child) =>
                  FadeTransition(opacity: animation, child: child),
        ))
        .whenComplete(() => _blindViewerOpen = false);
  }

  SeedProfile? _profileAtIndex() =>
      (_index >= 0 && _index < _profiles.length) ? _profiles[_index] : null;

  @override
  void didUpdateWidget(FeedScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Al volver a la pestaña Feed, recarga y re-excluye (matched/liked/pasados).
    bool reload = oldWidget.reloadToken != widget.reloadToken && !_loading;
    // Modo viaje que deja de CONTAR (se apaga, o el plan que lo incluía caduca
    // con la app abierta): mientras viajabas no se publicaban tus coordenadas y
    // las guardadas pueden ser de antes del viaje. Ahora vuelven a publicarse,
    // así que hay que mirar dónde estás de verdad antes de que los demás te vean
    // en la ciudad de la que te fuiste. Se compara el estado EFECTIVO (viaje +
    // plan): un cambio solo de plan no cambia el usuario y antes no se notaba.
    final bool wasTraveling = _travelEffectiveFor(oldWidget);
    final bool isTraveling = _travelEffectiveFor(widget);
    if (wasTraveling && !isTraveling) {
      _refreshLocation(LocationRefreshTrigger.travelEnded);
      reload = true;
    } else if (!wasTraveling && isTraveling) {
      reload = true;
    } else if (isTraveling && _travelKeyOf(oldWidget) != _travelKeyOf(widget)) {
      // Otro destino (o el centro que acaba de llegar de la auto-reparación).
      reload = true;
    }
    // El viaje ha caducado mientras la app seguía abierta (llega un usuario
    // recargado con la fecha ya pasada): se avisa y se apaga.
    if (_checkTravelExpired()) {
      _refreshLocation(LocationRefreshTrigger.travelEnded);
      reload = true;
    }
    // Otra persona (o la primera vez que llega el usuario): sus filtros
    // guardados, no los de la anterior.
    if (oldWidget.user?.uid != widget.user?.uid) {
      _filters = _seedFilters(widget.user, keepAiFrom: _filters);
      reload = true;
    }
    // El plan cambia con la app abierta: al caducar Plus, sus filtros dejan de
    // aplicarse YA (antes seguían excluyendo gente hasta reiniciar); al
    // comprarlo, vuelven los guardados.
    if (oldWidget.isPlus != widget.isPlus && _filters.hasPlusFilters) {
      reload = true;
    }
    if (reload) _load();
    // El documento ya trae la ubicación que habíamos adoptado: el respaldo deja
    // de hacer falta y se suelta. Si no, una lectura de esta sesión mandaba sobre
    // el documento el resto de la sesión, incluso cuando otro dispositivo
    // escribiera una posterior.
    final double? deviceLat = _deviceLat;
    final double? deviceLng = _deviceLng;
    final double? docLat = widget.user?.latitude;
    final double? docLng = widget.user?.longitude;
    if (deviceLat != null &&
        deviceLng != null &&
        docLat != null &&
        docLng != null &&
        LocationRefreshPolicy.distanceKm(deviceLat, deviceLng, docLat, docLng) <
            LocationRefreshPolicy.minMoveKm) {
      setState(() {
        _deviceLat = null;
        _deviceLng = null;
      });
    }
    // Petición externa de "buscar parecidos a mi referencia".
    if (oldWidget.visualSearchToken != widget.visualSearchToken &&
        widget.visualSearchToken > 0) {
      setState(() {
        _filters = _filters.copyWith(sortByVisualReference: true);
      });
      _load();
    }
  }

  /// Entra en la "segunda vuelta": re-ver los perfiles que pasaste.
  void _enterSecondRound() {
    setState(() => _secondRound = true);
    _load();
  }

  /// Sale de la segunda vuelta y vuelve al feed normal.
  void _exitSecondRound() {
    setState(() => _secondRound = false);
    _load();
  }

  Future<void> _load() async {
    // Generación de la carga: `_load()` se dispara desde varios sitios (arranque,
    // filtros, refresco de ubicación, `reloadToken`) y son varias lecturas de red
    // seguidas, así que dos pueden solaparse. Sin esta marca, la que acabara
    // primero (normalmente la vieja) se quedaba con el `setState` final y el mazo
    // que veía el usuario no correspondía a los filtros de la última petición.
    final int generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
      _activeBoostsByUid = const <String, ActiveBoost>{};
    });
    try {
      final String myUid = widget.user?.uid ?? '';
      // Se apuntan ANTES del primer await: si no, cualquier ronda de ubicación
      // que terminase durante las lecturas de red veía `_loadedLat == null`,
      // concluía "el feed se cargó sin ubicación" y disparaba una SEGUNDA carga
      // completa. En producción la ronda de ubicación (dos llamadas de canal
      // nativo) siempre gana esa carrera, así que era el doble de lecturas de
      // Firestore en cada apertura de la app, para todo el mundo.
      final bool aiSearchPending = _filters.aiSearchActive &&
          widget.canUseVisualMatch &&
          widget.aiVisualService != null;
      final bool travelingPending = !aiSearchPending && _travelEffective;
      // Viajando `_loadedLat/_loadedLng` se quedan en null A PROPÓSITO: son la
      // ubicación REAL con la que se cargó, y viajando el feed se mide desde el
      // destino (así un fix nuevo en casa no recarga nada).
      _loadedLat = (travelingPending || aiSearchPending) ? null : _effectiveLat;
      _loadedLng = (travelingPending || aiSearchPending) ? null : _effectiveLng;
      final List<SeedProfile> all = List.of(await widget.onLoadSeedProfiles());
      final criteria = _appliedFilters;
      final ranks = <String, int>{};
      final prefs = <String, String>{
        ...criteria.details,
        if (criteria.ethnicity != null) 'ethnicity': criteria.ethnicity!,
        if (criteria.religion != null) 'religion': criteria.religion!,
      };
      if (prefs.isNotEmpty && all.isNotEmpty) {
        for (int i = 0; i < all.length; i += 100) {
          ranks.addAll(await widget.matchService.filterCandidates(
            all.skip(i).take(100).map((p) => p.id).toList(),
            prefs,
            prefs.keys.where(criteria.isDealbreaker).toSet(),
          ));
          if (!mounted || generation != _loadGeneration) return;
        }
        all.removeWhere((p) => !ranks.containsKey(p.id));
      }
      // Excluidos, SEPARADOS POR MOTIVO (likes, pases, matches, bloqueos).
      FeedExclusions exclusions = const FeedExclusions();
      if (myUid.isNotEmpty) {
        FeedExclusions fetched;
        try {
          fetched = await widget.matchService.fetchExcludedUids(myUid);
        } catch (_) {
          fetched = FeedExclusions.unavailable;
        }
        if (!mounted || generation != _loadGeneration) return;
        // FALLAR CERRADO. Antes, si la lectura fallaba, el feed seguía con
        // NADIE excluido: volvían matches, likes ya dados y bloqueados (en la
        // app que se revisó por la Guideline 1.2). Lo que falle se cubre con la
        // última lectura buena de esta misma persona; y si no la hay (primera
        // carga), el feed NO se pinta: sale el estado de error con
        // "Reintentar". Un feed que no carga a la primera es un fastidio; uno
        // que te enseña a quien bloqueaste es un fallo de seguridad.
        final FeedExclusions? covered =
            fetched.coveredBy(_exclusionsUid == myUid ? _exclusions : null);
        if (covered == null) throw const _ExclusionsUnavailable();
        exclusions = covered;
        _exclusions = covered;
        _exclusionsUid = myUid;
      }
      // Segunda vuelta: solo se levantan los PASES normales. Lo duro (likes y
      // Attras, matches de cualquier estado —también el 'blocked' que delata
      // que alguien TE bloqueó—, bloqueos y los pases permanentes del directo)
      // se queda fuera siempre. Antes se restaban todos los pases del conjunto
      // mezclado y quien estaba excluido por un pase Y un bloqueo perdía las
      // dos cosas a la vez.
      final Set<String> excluded =
          exclusions.excludedFor(secondRound: _secondRound);
      final Set<String> disliked = exclusions.secondRoundCandidates;
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      // Lo que se aplica (sin Plus, sin los filtros de Plus).
      final FeedFilters filters = _appliedFilters;
      // Mi edad, para la reciprocidad del rango de edad.
      final int? myAge = widget.user?.age;
      // ¿Hay algún filtro IA PEDIDO? (independiente de si el plan lo permite).
      // Se guarda para poder avisar de que un filtro IA guardado ya no se
      // aplica: antes se ignoraba en silencio.
      final String promptQuery = _filters.promptQuery.trim();
      final bool aiEntitled =
          widget.canUseVisualMatch && widget.aiVisualService != null;
      // Búsqueda visual (Pro): buscar tu "tipo" es GLOBAL → no restringe por
      // ubicación ni curación de Slow Dating; la IA evalúa a todos los candidatos.
      final bool visualSearch = _filters.sortByVisualReference && aiEntitled;
      // Búsqueda por PROMPT (Pro): descripción en lenguaje natural. Como la
      // visual, es GLOBAL (no restringe por ubicación ni Slow Dating).
      final bool promptSearch = promptQuery.isNotEmpty && aiEntitled;
      _AiSearchState? aiState;
      if (!aiEntitled && _filters.aiSearchActive) {
        aiState = _AiSearchState(
          byPrompt: promptQuery.isNotEmpty,
          status: _AiSearchStatus.notEntitled,
          query: promptQuery,
        );
      }
      // Cualquier búsqueda IA (foto o prompt) desactiva distancia/curación.
      final bool aiSearch = visualSearch || promptSearch;
      // El radio elegido expresamente (onboarding o filtros) es estricto.
      // El valor de respaldo para cuentas antiguas sin preferencia conserva
      // el comportamiento de muestra hasta que elijan uno.
      final bool strictRadius = !aiSearch &&
          (filters.maxDistanceKm != null || widget.user?.maxDistanceKm != null);
      // Modo viajes (Tinder Passport): el feed se CENTRA en el destino: radio
      // alrededor del centro de la ciudad, país de destino y NUNCA las
      // coordenadas de casa. Solo si el viaje cuenta (vigente y con plan).
      final FeedOrigin? origin = aiSearch ? null : await _travelOrigin();
      if (!mounted || generation != _loadGeneration) return;
      final bool traveling = origin != null;
      // Las coordenadas de esta carga se apuntaron antes del primer await; aquí
      // solo se anulan si el estado cambió por medio (se activó el viaje o una
      // búsqueda IA), porque entonces no se filtra por la ubicación real.
      if (traveling || aiSearch) {
        _loadedLat = null;
        _loadedLng = null;
      }
      final String myCountry = aiSearch ? '' : (widget.user?.countryName ?? '');
      final String myCountryIso2 =
          aiSearch ? '' : (widget.user?.countryIso2 ?? '');
      bool travelWidened = false;
      List<SeedProfile> filtered;
      if (origin != null) {
        final ({List<SeedProfile> profiles, bool widened}) travel =
            TravelScope.filter(
          origin: origin,
          profiles: all,
          myUid: myUid,
          myGender: widget.user?.gender ?? '',
          myInterestedIn: widget.user?.interestedIn ?? const <String>[],
          excludedUids: excluded,
          filters: filters,
          myIntent: widget.user?.intentMode ?? IntentMode.dating,
          myAge: myAge,
        );
        filtered = travel.profiles;
        travelWidened = travel.widened;
      } else {
        filtered = FeedFilter.apply(
          profiles: all,
          myUid: myUid,
          myGender: widget.user?.gender ?? '',
          myInterestedIn: widget.user?.interestedIn ?? const <String>[],
          excludedUids: excluded,
          filters: filters,
          // En búsqueda IA no hay "mi" lat/lng (no filtra por distancia).
          myLat: _loadedLat,
          myLng: _loadedLng,
          myCountry: myCountry,
          myCountryIso2: myCountryIso2,
          defaultMaxKm: aiSearch ? null : widget.user?.maxDistanceKm,
          enforceRadius: strictRadius,
          // Viajeros publicados SIN centro (apps antiguas, ciudades que no se
          // pudieron situar): se saltaban el radio y salían en todo el país.
          // Solo entran para quien está en su ciudad de destino. La búsqueda
          // IA es global a propósito y no filtra por ubicación.
          travelersNeedGeo: !aiSearch,
          myCity: widget.user?.city ?? '',
          // Modo Amigos: filtra por compatibilidad de intención (default dating).
          myIntent: widget.user?.intentMode ?? IntentMode.dating,
          myAge: myAge,
        );
      }
      // RESPALDO cuando el PAÍS declarado es lo único que vacía el feed.
      //
      // Para quien acaba de cruzar una frontera y todavía tiene guardado el país
      // de antes (el geocodificador no ha podido actualizarlo): la regla de país
      // tira a los de alrededor y la de radio a los del país declarado.
      // Resultado: feed VACÍO, sin explicación y sin salida (el modo viaje es de
      // pago).
      //
      // Solo entra quien TIENE coordenadas dentro del radio y es de OTRO país:
      // sin coordenadas no se puede demostrar que esté "en tu zona" (entraban
      // perfiles sin ubicación de Kabul o Sídney, y viajeros de todo el mundo,
      // presentados como "gente de alrededor"), y alguien de tu propio país ya
      // lo descartó la primera pasada por otros motivos (ya visto, filtros), así
      // que un feed agotado no se rellena con extranjeros.
      bool countryFallback = false;
      if (filtered.isEmpty &&
          !traveling &&
          !aiSearch &&
          !_secondRound &&
          (myCountry.isNotEmpty || myCountryIso2.isNotEmpty) &&
          _loadedLat != null &&
          _loadedLng != null) {
        final List<SeedProfile> nearby = FeedFilter.apply(
          profiles: all,
          myUid: myUid,
          myGender: widget.user?.gender ?? '',
          myInterestedIn: widget.user?.interestedIn ?? const <String>[],
          excludedUids: excluded,
          filters: filters,
          myLat: _loadedLat,
          myLng: _loadedLng,
          myCountry: '',
          defaultMaxKm: widget.user?.maxDistanceKm,
          requireGeo: true,
          myIntent: widget.user?.intentMode ?? IntentMode.dating,
          myAge: myAge,
        )
            .where((SeedProfile p) =>
                FeedFilter.sameCountry(
                    myCountryIso2, myCountry, p.countryIso2, p.country) ==
                false)
            .toList(growable: false);
        if (nearby.isNotEmpty) {
          filtered = nearby;
          countryFallback = true;
        }
      }
      // RESPALDO DE MUESTRA: solo perfiles semilla dentro del radio conocido.
      // Se puede ignorar el país declarado (por ejemplo, tras cruzar una
      // frontera), pero no la distancia: una semilla de Málaga no debe entrar
      // en un feed de Madrid de 25 km. Nunca se mezclan personas reales ni se
      // aplica viajando o durante una búsqueda IA global.
      //
      // En la segunda vuelta NO entra nadie nuevo: solo vuelven las semillas
      // que pasaste, que es lo que promete esa pantalla. Sin esto, quien había
      // pasado muestras veía "Puedes volver a ver a las N personas que
      // pasaste" y, al pulsarlo, un mazo vacío (la regla de país las tira).
      bool sampleFallback = false;
      if (filtered.isEmpty && !traveling && !travelingPending && !aiSearch) {
        List<SeedProfile> samples = FeedFilter.sampleProfiles(
          profiles: all,
          myUid: myUid,
          myGender: widget.user?.gender ?? '',
          myInterestedIn: widget.user?.interestedIn ?? const <String>[],
          excludedUids: excluded,
          filters: filters,
          myCity: widget.user?.city ?? '',
          myLat: _loadedLat,
          myLng: _loadedLng,
          maxKm: _effectiveRadiusKm.round(),
          enforceRadius: strictRadius,
          myIntent: widget.user?.intentMode ?? IntentMode.dating,
          myAge: myAge,
        );
        if (_secondRound) {
          samples = samples
              .where((SeedProfile p) => disliked.contains(p.id))
              .toList(growable: false);
        }
        if (samples.isNotEmpty) {
          filtered = samples;
          sampleFallback = true;
        }
      }
      // Segunda vuelta: quédate SOLO con los pases que se pueden reconsiderar.
      if (_secondRound) {
        filtered = filtered
            .where((SeedProfile p) => disliked.contains(p.id))
            .toList(growable: false);
      }
      Map<String, ActiveBoost> activeBoosts = const <String, ActiveBoost>{};
      final BoostService? boostService =
          _callsOnly ? null : widget.boostService;
      if (boostService != null && filtered.isNotEmpty) {
        try {
          activeBoosts = await boostService.fetchActiveBoostsForUsers(
            filtered.map((SeedProfile p) => p.id),
          );
        } catch (_) {
          activeBoosts = const <String, ActiveBoost>{};
        }
      }
      if (!mounted || generation != _loadGeneration) return;
      // Ranking inteligente: si está activo el flag, precarga las señales
      // server-side (prefetch en lote) y construye el inyector signalsFor.
      // Personalización con IA (Datos→consentimiento): si el usuario la
      // desactiva, NO se usan señales personalizadas (orden orgánico neutro).
      final bool useSignals = widget.rankingConfig.enabled &&
          widget.rankingSignals != null &&
          (widget.user?.aiPersonalization ?? true);
      RankingSignals Function(SeedProfile)? signalsFor;
      if (useSignals) {
        try {
          await widget.rankingSignals!
              .prefetch(filtered.map((SeedProfile p) => p.id));
        } catch (_) {/* señales no disponibles: orden orgánico */}
        if (!mounted || generation != _loadGeneration) return;
        signalsFor = (SeedProfile p) => widget.rankingSignals!.signalsFor(p.id);
      }
      // Orden BASE orgánico (compatibilidad real). No salta filtros: solo ordena
      // lo ya filtrado. Los modos opt-in de abajo lo re-curan si están activos.
      //
      // La cercanía se mide desde el MISMO punto con el que se ha filtrado: el
      // destino si se viaja, la ubicación de esta carga si no, y ninguno en una
      // búsqueda IA (global). Antes el ranking leía siempre las coordenadas
      // reales del usuario y, viajando de Madrid a Cádiz, Madrid subía arriba.
      // Viajando tampoco se diversifica por ciudad: mandaría al final a la
      // tercera persona seguida de la ciudad de destino.
      final RankingOrigin rankingOrigin = origin != null
          ? origin.rankingOrigin
          : RankingOrigin(lat: _loadedLat, lng: _loadedLng);
      filtered = activeBoosts.isEmpty
          ? RankingScorer.rank(
              profiles: filtered,
              me: widget.user,
              signalsFor: signalsFor,
              config: widget.rankingConfig,
              diversify: !traveling,
              origin: rankingOrigin,
            )
          : BoostAwareRanker.rank(
              profiles: filtered,
              me: widget.user,
              activeBoosts: activeBoosts,
              signalsFor: signalsFor,
              config: widget.rankingConfig,
              diversify: !traveling,
              origin: rankingOrigin,
            );
      // Slow Dating (opt-in): cura el feed (menos perfiles, más afines e
      // intencionales). No se aplica en búsqueda visual (que es global).
      // Se le pasan los boosts activos porque, al recortar a sus 12 perfiles
      // por afinidad, borraba por completo el efecto del Boost pagado que
      // BoostAwareRanker acababa de aplicar (ver SlowDatingRanker.maxBoostBonus).
      //
      // En la segunda vuelta NO se recorta: volver a pasar a alguien no le
      // excluye (su dislike sigue ahí), así que el recorte a 12 por afinidad
      // sacaba SIEMPRE los mismos 12 y el resto de pases eran inalcanzables. La
      // segunda vuelta ya es un grupo pequeño y pedido a mano, y su pantalla
      // promete enseñar a "las N personas que pasaste".
      // Dentro de cada grupo de prioridad se mantiene el orden orgánico.
      if (ranks.isNotEmpty && !aiSearch) {
        final previous = filtered;
        filtered = [
          for (int hits = prefs.length; hits >= 0; hits--)
            for (final person in previous)
              if ((ranks[person.id] ?? 0) == hits) person,
        ];
      }
      if (!aiSearch &&
          !_secondRound &&
          (widget.user?.slowDatingEnabled ?? false)) {
        filtered = SlowDatingRanker.curate(
          profiles: filtered,
          me: widget.user,
          activeBoosts: activeBoosts,
        );
      }
      // Viajando, la gente de la ciudad de destino va PRIMERO. Va después de
      // ranking y Slow Dating a propósito: la ordenación por ciudad de antes
      // se hacía antes y el ranking la deshacía. Partición estable: dentro de
      // cada grupo se respeta el orden por afinidad.
      if (origin != null) {
        filtered = TravelScope.destinationFirst(filtered, origin);
      }
      // IA visual (Pro): ordena por parecido a la foto de referencia.
      if (visualSearch) {
        final ({
          List<SeedProfile> profiles,
          _AiSearchStatus status,
          int skipped
        }) res = await _sortByVisualReference(filtered);
        filtered = res.profiles;
        aiState = _AiSearchState(
          byPrompt: false,
          status: res.status,
          query: '',
          skipped: res.skipped,
        );
      } else if (promptSearch) {
        // IA por prompt (Pro): deja solo los que encajan con la descripción.
        final ({
          List<SeedProfile> profiles,
          _AiSearchStatus status,
          int skipped,
          List<String> signals,
          bool visualOff
        }) res = await _sortByPrompt(filtered);
        filtered = res.profiles;
        aiState = _AiSearchState(
          byPrompt: true,
          status: res.status,
          query: promptQuery,
          signals: res.signals,
          skipped: res.skipped,
          visualOff: res.visualOff,
        );
      }
      // En la experiencia de llamadas la señal de interés es igual para todos.
      Set<String> likedMe = const <String>{};
      if ((_callsOnly || widget.canSeeLikedMe) && myUid.isNotEmpty) {
        try {
          final List<Like> received =
              await widget.matchService.observeReceivedLikes(myUid).first;
          likedMe = received
              .map((Like l) => l.fromUid)
              .where((String id) => id.isNotEmpty)
              .toSet();
        } catch (_) {
          likedMe = const <String>{};
        }
        // Antes se reparticionaba SIEMPRE la lista (todos los "te dio like"
        // al frente). Con una búsqueda IA activa eso reventaba el orden por
        // encaje: el feed decía estar ordenado por parecido/descripción y en
        // realidad mandaba el like. Ahora, con IA, el like solo EMPUJA unas
        // posiciones dentro de ese orden; sin IA se mantiene "al frente".
        filtered = LikedMeRanker.apply(
          profiles: filtered,
          likedMeUids: likedMe,
          nudgePositions: aiSearch ? LikedMeRanker.defaultNudge : null,
        );
      }
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _excluded = excluded;
        _likedMeUids = likedMe;
        _dislikedUids = disliked;
        _activeBoostsByUid = activeBoosts;
        _aiSearch = aiState;
        _countryFallback = countryFallback;
        _sampleFallback = sampleFallback;
        _travelWidened = travelWidened;
        _rankedPool = filtered;
        _profiles = const <SeedProfile>[];
        _index = 0;
        // Pool nuevo: lo ya decidido vuelve a decidirlo el servidor (`excluded`
        // se acaba de releer), así que la memoria de sesión arranca limpia. Sin
        // esto, la segunda vuelta no podría reponer a quien pasaste.
        _consumed.clear();
        _impressedUid = '';
        _applyStoryWall();
        _pendingAd = false;
        // Pool nuevo: los gestos guardados apuntaban al muro anterior. Se
        // conserva `usedInSession` para no volver a decir "todavía no hay nada
        // que deshacer" a quien ya lo ha usado.
        _rewind = _rewindState.clearHistory();
        _rewinding = false;
        _loading = false;
      });
      // El stream se cae con cualquier error y no se resuscribe solo: "Recargar"
      // tiene que poder revivir el muro, no solo el pool.
      if (_storyWallActive && _storiesSub == null) _bindStories();
      _afterWallChanged();
    } catch (error) {
      if (!mounted || generation != _loadGeneration) {
        return;
      }
      setState(() {
        _error = error is _ExclusionsUnavailable
            ? error.message
            : 'No se pudo cargar el feed. ($error)';
        _loading = false;
      });
    }
  }

  String get _uid => widget.user?.uid ?? '';

  /// Cruza el pool ordenado con quien tiene historias vivas.
  ///
  /// La regla vive en [buildStoryWall] (función pura y testeable). Aquí solo se
  /// le pasa el estado del feed. Con el muro apagado (flag remoto en off o sin
  /// servicio de historias) NO se filtra por historias: Discover se degrada al
  /// feed de perfiles, porque una pantalla vacía para todo el mundo es una
  /// pantalla rota, no una decisión de producto.
  void _applyStoryWall() {
    final StoryWall wall = buildStoryWall(
      rankedPool: _rankedPool,
      storiesByOwner: _storiesByOwner,
      wallActive: _storyWallActive,
      // Bloquear a alguien tiene que sacarlo del muro (Guideline 1.2), y el muro
      // se recompone desde `_rankedPool` en cada snapshot: si el filtro solo
      // estuviera en la suscripción, el bloqueado reaparecía segundos después.
      excludedUids: _excluded,
      consumedUids: _consumed,
      currentUid: (_index >= 0 && _index < _profiles.length)
          ? _profiles[_index].id
          : null,
    );
    _profiles = wall.profiles;
    _index = wall.index;
  }

  /// Un anuncio cada N perfiles vistos (nunca al inicio).
  static const int _adFrequency = 7;
  int _swipesSinceAd = 0;
  bool _pendingAd = false;

  /// Pasa de tarjeta después de un gesto.
  ///
  /// [targetUid] es sobre QUIÉN fue el gesto y se pasa explícito porque no
  /// siempre es la tarjeta actual: con un modal abierto (la hoja de respuesta a
  /// una foto) el muro se recompone por debajo —el stream de historias es
  /// global— y `_profiles[_index]` puede apuntar ya a otra persona. Cogerlo del
  /// índice guardaba el rewind sobre alguien a quien no se le mandó nada y
  /// marcaba como decidida a una persona que el usuario ni había visto.
  void _advance({
    String? targetUid,
    FeedActionKind? rewindAction,
    bool notRewindable = false,
  }) {
    // Tras varios perfiles, inserta una ad card (si procede). No al arrancar.
    _swipesSinceAd++;
    final bool showAd = widget.adsEnabled &&
        AdsService.instance.supported &&
        _swipesSinceAd >= _adFrequency;
    final String? currentUid = _profileAtIndex()?.id;
    final String? acted = targetUid ?? currentUid;
    setState(() {
      if (acted != null) {
        if (rewindAction != null) {
          // Cuántos se guardan (uno o todos) lo decide el tramo dentro de
          // `record`. Aquí ya no hay ningún `if` de plan: cuando la regla estaba
          // partida entre este método y `_onRewind` no había forma de probarla.
          _rewind = _rewindState
              .record(RewindEntry(targetUid: acted, kind: rewindAction));
        } else if (notRewindable) {
          // Super Attra: el backend se niega a deshacerlo, así que se quita SU
          // entrada (por si esa persona ya estuviera guardada de antes) y solo
          // la suya. Vaciar el historial entero borraba los gestos anteriores,
          // que siguen siendo deshacibles, y encima lo hacía aunque el Attra
          // acabara fallando por saldo.
          _rewind = _rewindState.forget(acted);
        }
        // Decidido (like, pase, Attra o vistas todas sus historias): no puede
        // volver a salir cuando el muro se recomponga.
        _consumed.add(acted);
      }
      if (acted == null || acted == currentUid) {
        // A la siguiente persona TODAVÍA SIN DECIDIR. Tras una marcha atrás el
        // índice vuelve a una carta anterior y lo que hay detrás puede estar ya
        // decidido (un Attra, un match): el `+= 1` a pelo la volvía a enseñar
        // —y dejaba pasarla, escribiendo un dislike junto a un Attra pagado o
        // reabriendo el diálogo de un match que ya existía—.
        int next = _index + 1;
        while (
            next < _profiles.length && _consumed.contains(_profiles[next].id)) {
          next++;
        }
        _index = next;
      } else {
        // El gesto era sobre otra persona (el muro cambió con el modal abierto):
        // se recompone el muro para sacarla, pero NO se avanza el índice, que
        // saltaría a quien está delante sin que el usuario haya decidido nada
        // sobre él.
        _applyStoryWall();
      }
      if (showAd) {
        _swipesSinceAd = 0;
        _pendingAd = true;
      }
    });
    _precacheNext();
    _recordCurrentImpression();
  }

  /// Deshace el avance optimista de un gesto que el backend ha RECHAZADO sin
  /// escribir nada (tope diario de likes): la persona deja de estar decidida,
  /// su gesto sale del historial de marcha atrás y la carta vuelve delante.
  ///
  /// Se busca por UID y no se restaura el índice guardado: con gestos
  /// encadenados en vuelo o el muro recompuesto, esa posición puede ser ya de
  /// otra persona (igual que en [_onRewind]).
  void _undoAdvance(String uid) {
    if (!mounted) return;
    setState(() {
      _consumed.remove(uid);
      _rewind = _rewindState.forget(uid);
      // El anuncio que ese gesto hubiera traído tampoco toca.
      if (_pendingAd && _swipesSinceAd == 0) {
        _pendingAd = false;
        _swipesSinceAd = _adFrequency - 1;
      } else if (_swipesSinceAd > 0) {
        _swipesSinceAd--;
      }
      int found = _profiles.indexWhere((SeedProfile p) => p.id == uid);
      if (found < 0) {
        _applyStoryWall();
        found = _profiles.indexWhere((SeedProfile p) => p.id == uid);
      }
      if (found >= 0) _index = found;
      // La tarjeta salió volando con el gesto: si vuelve la misma persona sin
      // que se haya pintado nada entre medias, no hay cambio de perfil que la
      // recoloque.
      _cardResetToken++;
    });
    _precacheNext();
    _recordCurrentImpression();
  }

  /// Ver [_SwipeCard.resetToken].
  int _cardResetToken = 0;

  void _removeRewindActionFor(String targetUid) {
    final RewindState next = _rewindState.forget(targetUid);
    if (identical(next, _rewind)) return;
    setState(() => _rewind = next);
  }

  /// Registra como "mostrado" el perfil actualmente visible (impresión).
  void _recordCurrentImpression() {
    if (_uid.isEmpty || _index < 0 || _index >= _profiles.length) return;
    final SeedProfile profile = _profiles[_index];
    // El muro se recompone con cada snapshot del stream global de historias: sin
    // esta guarda, cada uno mandaba otra impresión de Boost (una llamada de red)
    // por la misma persona sin que hubiera cambiado nada en pantalla.
    if (profile.id == _impressedUid) return;
    _impressedUid = profile.id;
    widget.metrics?.recordImpression(_uid, profile.id);
    if (_activeBoostsByUid.containsKey(profile.id)) {
      widget.boostService
          ?.recordBoostImpression(profile.id, feedEventId: 'feed_${profile.id}')
          .catchError((_) {});
    }
  }

  /// Precarga en memoria la foto de la SIGUIENTE tarjeta (y la 2ª de la actual)
  /// para que el swipe sea instantáneo, sin flash de carga. Best-effort.
  void _precacheNext() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final List<String> toWarm = <String>[];
      // Precalienta las DOS siguientes tarjetas (swipe encadenado fluido).
      for (int step = 1; step <= 2; step++) {
        final int n = _index + step;
        if (n >= _profiles.length) break;
        if (_storyWallActive) {
          // En el muro la portada NO es la foto de perfil sino la primera
          // historia: precalentar la foto de perfil calentaría justo lo que no
          // se va a ver (y encima es lo que se oculta a ciegas).
          for (final Story s
              in _storiesByOwner[_profiles[n].id] ?? const <Story>[]) {
            final String url =
                s.previewUrl.isNotEmpty ? s.previewUrl : s.imageUrl;
            if (url.isNotEmpty) toWarm.add(url);
          }
          continue;
        }
        toWarm.add(_profiles[n].primaryPhotoUrl);
        final List<String> g = _profiles[n].galleryUrls;
        if (g.length > 1) toWarm.add(g[1]);
      }
      for (final String url in toWarm) {
        AttraImage.precache(context, url);
      }
    });
  }

  void _snack(String message) {
    if (!mounted) return;
    // Se retira el aviso que hubiera antes de poner el nuevo: los SnackBar se
    // ENCOLAN, y encadenando gestos (deshacer y volver a pulsar) el usuario leía
    // la respuesta del gesto anterior mientras la del suyo esperaba turno cuatro
    // segundos.
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Tramo vigente, recalculado desde los props en cada lectura (el plan cambia
  /// en caliente).
  RewindTier get _rewindTier => RewindTier.forPlan(
        canRewind: _callsOnly || widget.canRewind,
        unlimited: _callsOnly || widget.rewindUnlimited,
      );

  /// La marcha atrás con el tramo de AHORA. Es lo que se pinta y lo que se
  /// modifica: nunca se toca `_rewind` directamente.
  RewindState get _rewindState => _rewind.withTier(_rewindTier);

  /// Marcha atrás. La ÚNICA ruta: la usan el botón de la tarjeta del feed y el
  /// del visor a ciegas.
  ///
  /// Antes lo único que ofrecía deshacer era un SnackBar de 4 segundos tras cada
  /// like o pase: si no lo cazabas, no había forma de volver. Y desde el muro de
  /// historias no había ninguna, porque las acciones se toman en el visor.
  Future<void> _onRewind() async {
    if (_rewinding) return;
    // Un like o un pase TODAVÍA EN VUELO no se puede deshacer: `rewindFeedAction`
    // leería el documento antes de que la transacción de `sendLike` lo
    // escribiera, contestaría "no había nada que deshacer" y el like acabaría
    // enviado igualmente. Y arrepentirse en el segundo siguiente es justo la
    // razón de ser de este botón, así que la carrera no es teórica.
    if (_sending > 0) {
      _snack('Tu último gesto todavía está saliendo. Prueba en un segundo.');
      return;
    }
    final RewindState state = _rewindState;
    switch (state.status) {
      case RewindStatus.locked:
        // Free ve el botón a propósito (es el gancho), pero al pulsarlo tiene
        // que entender POR QUÉ no pasa nada y qué le daría cada plan.
        widget.metrics?.log(FeedMetricsService.rewindBlocked,
            uid: _uid,
            targetUid:
                state.history.isEmpty ? null : state.history.last.targetUid,
            meta: <String, dynamic>{'tier': _planLabel});
        _snack(state.lockedMessage);
        if (!_callsOnly) widget.onOpenUpgrade?.call();
        return;
      case RewindStatus.empty:
        // Sin nada guardado el botón no puede quedarse mudo: parecería roto.
        _snack(state.emptyMessage);
        return;
      case RewindStatus.ready:
        break;
    }

    final RewindEntry action = state.pending!;
    setState(() => _rewinding = true);
    try {
      // Se LEE el bool: el backend distingue "deshecho" de "no había nada que
      // deshacer" (`rewound`) precisamente para esto. Tirarlo hacía que un gesto
      // que nunca llegó a escribirse (tope diario alcanzado, pase que falló y se
      // tragó su error) se cobrara como marcha atrás gastada y encima se
      // anunciara como "Hecho".
      final bool rewound = await widget.matchService.rewindFeedAction(
        targetUid: action.targetUid,
        action: action.kind.wireName,
      );
      if (!mounted) return;
      bool volvio = false;
      setState(() {
        _pendingAd = false;
        _excluded = <String>{..._excluded}..remove(action.targetUid);
        // Y de la última lectura buena, que es con la que se cubre una lectura
        // fallida: si no, quien acabas de recuperar volvería a quedar fuera.
        _exclusions = _exclusions?.withoutGesture(action.targetUid);
        // Deshecha la acción, deja de estar decidido: puede volver a salir.
        // Sin esto el perfil no reaparece y el usuario habría gastado su marcha
        // atrás para nada.
        _consumed.remove(action.targetUid);
        // Se busca por UID, no por la posición guardada: el muro se recompone
        // solo (historias que caducan, bloqueos) y el índice de entonces puede
        // apuntar ya a otra persona.
        int found =
            _profiles.indexWhere((SeedProfile p) => p.id == action.targetUid);
        if (found < 0) {
          // Ya no estaba en el muro. Se recompone AQUÍ, con `_consumed` y
          // `_excluded` recién limpiados: si solo la sacaba una de esas dos
          // listas, vuelve ahora mismo en vez de esperar a un snapshot ajeno o a
          // una recarga (que además borra el historial).
          _applyStoryWall();
          found =
              _profiles.indexWhere((SeedProfile p) => p.id == action.targetUid);
        }
        volvio = found >= 0;
        if (volvio) _index = found;
        // Solo cuenta como marcha atrás GASTADA si el servidor deshizo algo. Si
        // no había nada registrado se olvida el gesto (no era deshacible) pero
        // no se le cobra al usuario su única marcha atrás.
        _rewind = rewound
            ? _rewindState.undoFor(action.targetUid)
            : _rewindState.forget(action.targetUid);
        _rewinding = false;
      });
      if (rewound) {
        // Sin este evento no hay forma de responder a la pregunta que paga la
        // función ("¿se usa la marcha atrás?"), y el embudo se queda con los
        // likeSent/nopeSent de gestos que ya no existen.
        widget.metrics?.log(FeedMetricsService.rewindUsed,
            uid: _uid,
            targetUid: action.targetUid,
            meta: <String, dynamic>{
              'kind': action.kind.wireName,
              'tier': _planLabel,
            });
      }
      if (!rewound) {
        _snack('Ese gesto no llegó a registrarse, así que no te hemos gastado '
            'la marcha atrás.');
      } else if (!volvio) {
        // Se ha deshecho de verdad, pero no hay a quién enseñar: decirlo es la
        // diferencia entre "el botón está roto" y "ya está hecho".
        _snack('Hecho. Ahora mismo no podemos volver a enseñártela; '
            'reaparecerá en cuanto recargues el feed.');
      } else {
        // Se dice lo que queda DESPUÉS de deshacer: es la diferencia entre
        // "puedes seguir" (Pro) y "hasta el siguiente gesto" (Plus).
        _snack(_rewindState.doneMessage);
      }
      _precacheNext();
      _recordCurrentImpression();
    } on MatchServiceException catch (error) {
      _snack(error.message);
      // El gesto solo se OLVIDA cuando el "no" es definitivo (ya hay match, era
      // un Attra, no es tuyo). `_call` envuelve TODAS las
      // FirebaseFunctionsException por igual, así que olvidarlo siempre se comía
      // la única marcha atrás de un Plus por un bache de cobertura —dejando el
      // gesto vivo en el servidor y el botón diciendo "ya no queda nada", que
      // era falso.
      if (mounted && _isPermanentRewindError(error.code)) {
        setState(() => _rewind = _rewindState.forget(action.targetUid));
      }
    } catch (_) {
      // `_call` solo envuelve las FirebaseFunctionsException: un
      // PlatformException del plugin, un timeout o un error de serialización
      // salían crudos, y como el botón invoca esto como VoidCallback el Future
      // se descartaba sin observar. El usuario veía girar el icono y nada más.
      _snack('No hemos podido deshacerlo. Inténtalo otra vez.');
    } finally {
      if (mounted && _rewinding) {
        setState(() => _rewinding = false);
      }
    }
  }

  /// Códigos de `rewindFeedAction` que significan "esto no se va a poder
  /// deshacer NUNCA". El resto (`unavailable`, `deadline-exceeded`, `internal`,
  /// `resource-exhausted`…) son transitorios y el gesto se conserva.
  static bool _isPermanentRewindError(String? code) =>
      code == 'failed-precondition' ||
      code == 'permission-denied' ||
      code == 'invalid-argument';

  String get _planLabel => widget.isPro
      ? 'pro'
      : widget.isPlus
          ? 'plus'
          : 'free';

  /// Attra Clear §2: ¿bloquear este like/Attra por exceso de conversaciones
  /// pendientes? Muestra el bottom sheet (bloqueo SUAVE) y devuelve true si se
  /// debe abortar la acción. Nunca bloquea acciones de seguridad ni en modo
  /// ocupado, y solo si el flag está activo.
  Future<bool> _pendingBlocks({required bool isAttra}) async {
    // El historial de mensajes no limita el acceso a las llamadas.
    if (_callsOnly) return false;
    final AntiGhostingConfig? cfg = widget.antiGhostingConfig;
    final PendingConversationsController? pc = widget.pendingController;
    if (cfg == null || pc == null || !cfg.enabled || !cfg.pendingLimitEnabled) {
      return false;
    }
    if (widget.isBusy) return false; // §12: no penaliza en modo ocupado
    final bool softBlock = isAttra
        ? cfg.softBlockAttrasWhenPendingExceeded
        : cfg.softBlockLikesWhenPendingExceeded;
    if (!softBlock) return false;
    final int limit =
        cfg.pendingLimitForPlan(isPlus: widget.isPlus, isPro: widget.isPro);
    final int count = pc.pendingCount(cfg.pendingMaxAgeHours);
    if (count < limit) return false;

    final AntiGhostingAnalytics analytics =
        AntiGhostingAnalytics(uid: _uid, metrics: widget.metrics);
    analytics.logPendingLimitReached(pendingCount: count, userPlan: _planLabel);
    if (!mounted) return true;
    final PendingLimitAction? action =
        await PendingLimitBottomSheet.show(context, pendingCount: count);
    if (action != null && action != PendingLimitAction.notNow) {
      analytics.logPendingLimitCta(
          action: action.name, pendingCount: count, userPlan: _planLabel);
      if (action == PendingLimitAction.viewConversations ||
          action == PendingLimitAction.closeSome) {
        widget.onOpenChats?.call();
      }
    }
    return true; // bloqueado: no se envía el like/Attra
  }

  Future<void> _onLikeProfile(SeedProfile profile) async {
    // Sin SnackBar de "Like enviado / Deshacer": era la ÚNICA forma de volver
    // atrás y duraba 4 segundos. Ahora deshacer es un botón permanente (en la
    // tarjeta y en el visor a ciegas), así que el aviso fugaz solo tapaba la
    // barra de acciones del visor.
    _advance(targetUid: profile.id, rewindAction: FeedActionKind.like);
    await _sendAndHandle(
        () => widget.matchService.sendLike(profile.id), profile);
  }

  Future<void> _onPass(SeedProfile profile) async {
    _advance(targetUid: profile.id, rewindAction: FeedActionKind.pass);
    _markSending(1);
    try {
      await widget.matchService.passProfile(profile.id);
      widget.metrics
          ?.log(FeedMetricsService.nopeSent, uid: _uid, targetUid: profile.id);
    } catch (_) {
      if (!mounted) return;
      _undoAdvance(profile.id);
      _snack('No se pudo confirmar el pase. Inténtalo de nuevo.');
      // Descartar es best-effort: el gesto SE QUEDA en el historial aunque
      // falle. Deshacerlo entonces no encuentra dislike, el backend contesta
      // `rewound: false` y `_onRewind` repone a la persona sin cobrar la marcha
      // atrás, que es exactamente lo que el usuario quiere en ese caso.
    } finally {
      _markSending(-1);
    }
  }

  /// Desde el perfil o el muro a ciegas. El Super Like no incluye texto,
  /// no revela detalles de las historias y no se puede deshacer.
  Future<void> _onSuperAttra(SeedProfile profile) async {
    if (await _pendingBlocks(isAttra: true)) return;
    if (!mounted || _sending > 0 || _rewinding) return;
    // El servidor decide si queda el Super Like semanal, incluso con saldo cero.
    _advance(targetUid: profile.id, notRewindable: true);
    await _sendAndHandle(
        () => widget.matchService.sendAttra(profile.id), profile,
        isAttra: true);
  }

  bool get _callsOnly => widget.violetCover || widget.conversations != null;

  Future<void> _onRespondToPhoto(
    SeedProfile profile,
    AdditionalPhoto photo,
    PhotoResponseKind kind,
  ) async {
    if (_callsOnly) return;
    if (await _pendingBlocks(isAttra: kind == PhotoResponseKind.attra)) {
      return;
    }
    if (!mounted) return;
    if (kind == PhotoResponseKind.attra && widget.attrasBalance <= 0) {
      _snack('Ya usaste tu Super Like semanal');
      return;
    }
    final PhotoResponseResult? res = await PhotoResponseSheet.show(
      context,
      kind: kind,
      name: profile.displayName,
      photoUrl: photo.url,
      attraBalance: widget.attrasBalance,
      canComment: false,
    );
    if (res == null || !mounted) return;
    final String? photoId = photo.storagePath.isNotEmpty
        ? photo.storagePath
        : photo.url.isNotEmpty
            ? photo.url
            : null;
    if (res.kind == PhotoResponseKind.like) {
      _advance(targetUid: profile.id, rewindAction: FeedActionKind.like);
      await _sendAndHandle(
        () => widget.matchService.sendLike(profile.id, targetPhotoId: photoId),
        profile,
      );
    } else {
      _advance(targetUid: profile.id, notRewindable: true);
      await _sendAndHandle(
        () => widget.matchService.sendAttra(profile.id, targetPhotoId: photoId),
        profile,
        isAttra: true,
      );
    }
  }

  /// Responder a un prompt: MISMO camino que responder a una foto (gate de
  /// pendientes, saldo, métrica, avance con rewind). Antes mandaba el like o el
  /// Attra y ya: la tarjeta se quedaba en pantalla (parecía que no había ido),
  /// no se podía deshacer, no contaba en el embudo y se saltaba el límite de
  /// conversaciones pendientes. Si hacía match, al cerrar el diálogo la
  /// persona seguía delante y un pase le escribía un dislike a un match.
  Future<void> _onRespondToPrompt(
      SeedProfile profile, PublicPrompt prompt) async {
    if (_callsOnly) return;
    final PhotoResponseResult? res = await PromptResponseSheet.show(
      context,
      name: profile.displayName,
      question: prompt.question,
      answer: prompt.answer,
      attraBalance: widget.attrasBalance,
      canComment: false,
    );
    if (res == null || !mounted) return;
    final bool isAttra = res.kind == PhotoResponseKind.attra;
    // El gate va DESPUÉS de la hoja: aquí el tipo (like o Attra) se elige
    // dentro, y cada uno tiene su propio interruptor de bloqueo suave.
    if (await _pendingBlocks(isAttra: isAttra)) return;
    if (!mounted) return;
    if (isAttra && widget.attrasBalance <= 0) {
      _snack('Ya usaste tu Super Like semanal');
      return;
    }
    // `targetUid` explícito: con la hoja abierta el muro puede haberse
    // recompuesto y la carta actual ser ya otra persona (ver [_advance]).
    if (!isAttra) {
      _advance(targetUid: profile.id, rewindAction: FeedActionKind.like);
      await _sendAndHandle(
        () => widget.matchService.sendLike(
          profile.id,
          promptId: prompt.id,
          promptQuestion: prompt.question,
          promptAnswer: prompt.answer,
        ),
        profile,
      );
    } else {
      _advance(targetUid: profile.id, notRewindable: true);
      await _sendAndHandle(
        () => widget.matchService.sendAttra(
          profile.id,
          promptId: prompt.id,
          promptQuestion: prompt.question,
          promptAnswer: prompt.answer,
        ),
        profile,
        isAttra: true,
      );
    }
  }

  /// Intereses en común con [profile] (case-insensitive, conserva el texto del
  /// otro perfil). Para la pantalla de match.
  List<String> _sharedInterestsWith(SeedProfile profile) {
    final Set<String> mine = <String>{
      for (final String i in widget.user?.interests ?? const <String>[])
        i.trim().toLowerCase()
    }..removeWhere((String s) => s.isEmpty);
    if (mine.isEmpty) return const <String>[];
    return profile.interests
        .where((String i) => mine.contains(i.trim().toLowerCase()))
        .take(4)
        .toList(growable: false);
  }

  /// Gestos EN VUELO (like/Attra/pase que el backend todavía no ha confirmado).
  ///
  /// Es un contador y no un bool porque el visor a ciegas y la tarjeta pueden
  /// encadenar gestos antes de que el anterior conteste. Mientras haya alguno,
  /// la marcha atrás espera: deshacer un like que aún no se ha escrito es un
  /// no-op que además deja el like enviado.
  int _sending = 0;

  void _markSending(int delta) {
    _sending += delta;
    if (mounted) setState(() {});
  }

  Future<void> _sendAndHandle(
      Future<MatchFlowResult> Function() call, SeedProfile profile,
      {bool isAttra = false}) async {
    final MatchFlowResult result;
    _markSending(1);
    try {
      result = await call();
    } catch (error) {
      if (!mounted) return;
      _undoAdvance(profile.id);
      _snack(error is MatchServiceException
          ? error.message
          : 'No se pudo confirmar el envío. Revisa la conexión.');
      return;
    } finally {
      // Se suelta ANTES de los diálogos (match, revelado): son del usuario, no
      // de la red, y mantener el botón en espera mientras están abiertos lo
      // dejaría bloqueado minutos.
      _markSending(-1);
    }
    if (!mounted) return;
    try {
      if (result.outcome == MatchOutcome.matched ||
          result.outcome == MatchOutcome.liked) {
        widget.metrics?.log(
            isAttra
                ? FeedMetricsService.attraSent
                : FeedMetricsService.likeSent,
            uid: _uid,
            targetUid: profile.id);
      }
      switch (result.outcome) {
        case MatchOutcome.matched:
          _removeRewindActionFor(profile.id);
          widget.metrics?.log(FeedMetricsService.matchCreated,
              uid: _uid, targetUid: profile.id);
          final String matchId = result.matchId ?? result.chatId ?? '';
          bool openedCall = false;
          await showMatchCreatedDialog(
            context,
            name: profile.displayName,
            photoUrl: profile.primaryPhotoUrl,
            hasAttra: isAttra,
            currentUserPhotoUrl: widget.user?.photoUrl,
            sharedInterests: _sharedInterestsWith(profile),
            onOpenChat: matchId.isEmpty || widget.conversations == null
                ? null
                : () {
                    openedCall = true;
                    _proposeCall(matchId, profile);
                  },
          );
          // La recompensa del muro a ciegas: hasta aquí solo se han visto
          // nombre, edad e historias. Solo se revela cuando el match viene del
          // muro; en el feed de perfiles ya se había visto todo y este paso
          // sobraría.
          if (!openedCall && _storyWallActive && mounted) {
            await _revealProfile(profile);
          }
          break;
        case MatchOutcome.limitReached:
          // El like NO se ha escrito: la carta vuelve. Antes el avance
          // optimista se quedaba y cada like al tope se comía a una persona
          // hasta la siguiente recarga, sin like, sin aviso a nadie y sin
          // marcha atrás para Free.
          _undoAdvance(profile.id);
          _snack('Has alcanzado el límite de likes de hoy (25).');
          if (!_callsOnly && !_likeLimitPaywallShown) {
            _likeLimitPaywallShown = true;
            widget.onOpenUpgrade?.call();
          }
          break;
        case MatchOutcome.insufficientAttras:
          _undoAdvance(profile.id);
          _snack('Ya usaste tu Super Like semanal');
          break;
        case MatchOutcome.blocked:
          _snack('No puedes interactuar con este perfil.');
          break;
        case MatchOutcome.liked:
          break;
        case MatchOutcome.error:
          _undoAdvance(profile.id);
          _snack('No se pudo confirmar el envío. Inténtalo de nuevo.');
          break;
        case MatchOutcome.alreadyLiked:
          _removeRewindActionFor(profile.id);
          break;
      }
    } on MatchServiceException catch (error) {
      _snack(error.message);
    }
  }

  /// Revela el perfil completo tras un match nacido en el muro a ciegas.
  Future<void> _revealProfile(SeedProfile profile) async {
    await ProfileRevealScreen.show(
      context,
      name: profile.displayName,
      age: profile.age,
      photoUrl: profile.primaryPhotoUrl,
      onOpenProfile: () {
        // Se cierra la pantalla de revelado antes de abrir el perfil: si no,
        // volver del perfil te devolvía al revelado, que ya no pinta nada.
        Navigator.of(context).pop();
        Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ProfileViewScreen(
            profile: profile,
            matchService: widget.matchService,
          ),
        ));
      },
    );
  }

  void _proposeCall(String matchId, SeedProfile profile) {
    if (!mounted || matchId.isEmpty) return;
    widget.conversations?.openThread(
        context,
        matchId,
        ProfileSummary(
          uid: profile.id,
          displayName: profile.displayName,
          photoUrl: profile.primaryPhotoUrl,
          verified: profile.verified,
          age: profile.age,
          city: profile.city,
          interests: profile.interests,
        ));
  }

  Future<void> _openFilters() async {
    final FeedFilters? result = await FiltersScreen.show(
      context,
      initial: _filters,
      isPlus: widget.isPlus,
      canVisualMatch: widget.canUseVisualMatch,
      radiusKm: _effectiveRadiusKm.round(),
    );
    _applyFilters(result);
  }

  void _applyFilters(FeedFilters? result) {
    if (result == null || !mounted) return;
    setState(() => _filters = result);
    _saveFilters(result);
    _load();
  }

  /// Guarda los filtros elegidos (best-effort: sin red, Firestore la encola;
  /// si falla, el feed sigue funcionando con ellos en esta sesión).
  void _saveFilters(FeedFilters filters) {
    final Future<void> Function(FeedFilters)? save = widget.onSaveFilters;
    if (save == null) return;
    unawaited(save(filters).catchError((Object error) {
      if (kDebugMode) debugPrint('[Attra][Filtros] no se guardaron: $error');
    }));
  }

  /// Chip de un filtro de Plus. Sin el plan lleva candado y lleva al paywall:
  /// abrir un editor para luego no aplicar nada sería engañoso.
  Widget _plusFilterChip({
    required String label,
    required bool active,
    required Future<FeedFilters?> Function(BuildContext, FeedFilters) edit,
  }) {
    final bool locked = !widget.isPlus;
    return FeedFilterChip(
      label: label,
      active: !locked && active,
      locked: locked,
      onTap: () async {
        if (locked) {
          final VoidCallback? upgrade =
              _callsOnly ? null : widget.onOpenUpgrade;
          upgrade != null ? upgrade() : await _openFilters();
          return;
        }
        _applyFilters(await edit(context, _filters));
      },
    );
  }

  /// Fila de filtros rápidos al estilo Hinge: ajustes completos + un chip por
  /// filtro, relleno cuando está puesto. Sustituye a la cabecera con título, que
  /// ocupaba una fila entera para decir "Descubrir".
  Widget _filterBar() {
    // Lo que se APLICA: sin Plus, sus filtros no cuentan en el badge.
    final FeedFilters f = _appliedFilters;
    final int radiusKm = _effectiveRadiusKm.round();
    // Modo viajes: antes un globo suelto; ahora un chip más, relleno si estás
    // de viaje, que es cuando está cambiando de dónde salen los perfiles. Con
    // el plan caducado el viaje no cuenta y el chip no puede decir lo contrario.
    final bool traveling = _travelEffective;
    final VoidCallback? onOpenTravel = widget.onOpenTravel;
    // La forma de publicar historia tiene que seguir a mano mientras el muro
    // exista: sin ella, un muro que solo enseña a quien tiene historia viva se
    // vacía solo en 72 h.
    final String uid = widget.user?.uid ?? '';
    final StoryService? storyService = widget.storyService;
    final Widget? myStoryButton =
        (_storiesEnabled && storyService != null && uid.isNotEmpty)
            ? MyStoryButton(currentUid: uid, storyService: storyService)
            : null;
    return FeedFilterBar(
      activeCount: f.activeCount,
      onOpenAll: _openFilters,
      chips: <Widget>[
        if (widget.user?.slowDatingEnabled ?? false) const SlowDatingBadge(),
        FeedFilterChip(
          key: const ValueKey<String>('feed-chip-age'),
          label: 'Edad',
          active: f.minAge != FeedFilters.ageFloor ||
              f.maxAge != FeedFilters.ageCeil,
          onTap: () async =>
              _applyFilters(await QuickFilterSheet.age(context, _filters)),
        ),
        FeedFilterChip(
          key: const ValueKey<String>('feed-chip-distance'),
          // El radio que se está aplicando, siempre: sin él, "Distancia"
          // apagado se leía como "sin límite" mientras el feed cortaba en el
          // radio del onboarding. Corto (icono + km) para que la fila de chips
          // siga cabiendo en un móvil.
          icon: Icons.near_me_outlined,
          label: '$radiusKm km',
          active: f.maxDistanceKm != null,
          onTap: () async => _applyFilters(await QuickFilterSheet.distance(
              context, _filters,
              radiusKm: radiusKm)),
        ),
        _plusFilterChip(
          label: 'Altura',
          active: f.heightActive,
          edit: QuickFilterSheet.height,
        ),
        _plusFilterChip(
          label: 'Qué busca',
          active: f.relationshipGoal != null,
          edit: QuickFilterSheet.goal,
        ),
        if (onOpenTravel != null)
          FeedFilterChip(
            label: 'Viajes',
            icon:
                traveling ? Icons.travel_explore_rounded : Icons.public_rounded,
            active: traveling,
            onTap: onOpenTravel,
          ),
      ],
      trailing: <Widget>[
        if (myStoryButton != null) myStoryButton,
        ...widget.headerActions,
      ],
    );
  }

  /// Cabecera violeta: la MISMA en la ficha, al cargar, sin perfiles, con error
  /// y con avisos. Antes solo la llevaba la ficha y los demás estados enseñaban
  /// un instante la fila de filtros antigua al volver a la pestaña.
  ///
  /// [tools] son las acciones de la ficha (deshacer y seguridad). Con
  /// [showBrand] en false solo salen ellas: la marca ya está arriba.
  Widget _violetHeader({
    Widget? tools,
    bool showBrand = true,
    bool onPhoto = true,
  }) {
    final String uid = widget.user?.uid ?? '';
    final StoryService? stories = widget.storyService;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 14, 0),
        child: LayoutBuilder(builder: (context, box) {
          if (!showBrand) {
            return Align(alignment: Alignment.centerRight, child: tools);
          }
          final title = Row(children: [
            Expanded(
                child: Semantics(
              button: true,
              label: 'Filtros rápidos',
              child: GestureDetector(
                onTap: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => SafeArea(
                      child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: _filterBar(),
                  )),
                ),
                child: VioletTitle('attra',
                    size: 42,
                    white: onPhoto ||
                        Theme.of(context).brightness == Brightness.dark),
              ),
            )),
            // Con el muro de historias no hay otra forma de publicar la tuya.
            if (_storyWallActive && stories != null && uid.isNotEmpty)
              MyStoryButton(currentUid: uid, storyService: stories),
            ...widget.headerActions,
            VioletCircle(Icons.tune_rounded, 'Filtros', _openFilters),
          ]);
          if (tools == null) return title;
          // Reservar hueco para la marca incluso con notificaciones y directo.
          if (box.maxWidth < 266 + 48 * widget.headerActions.length) {
            return Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [title, const SizedBox(height: 4), tools]);
          }
          return Row(children: [
            Expanded(child: title),
            const SizedBox(width: 4),
            tools,
          ]);
        }),
      ),
    );
  }

  /// Todavía no hay nada que enseñar: ni ficha, ni error, ni feed agotado.
  bool get _showsSkeleton =>
      _loading ||
      !_storiesFlagResolved ||
      (_storyWallActive && !_storiesLoaded);

  /// Ficha de perfil que se está leyendo ahora mismo, si la hay.
  SeedProfile? get _cardProfile {
    if (_loading || _error != null || _pendingAd || _storyWallActive) {
      return null;
    }
    if (_index < 0 || _index >= _profiles.length) return null;
    return _profiles[_index];
  }

  bool get _chromeHidden {
    final SeedProfile? card = _cardProfile;
    return card != null && card.id == _chromeHiddenFor;
  }

  /// Scroll vertical de la ficha: decide si se pliega la cabecera.
  bool _onCardScroll(ScrollNotification n) {
    // Solo el scroll de la propia ficha (el más cercano) y en vertical: los
    // carruseles horizontales de dentro no pintan nada aquí.
    if (n is! ScrollUpdateNotification ||
        n.depth != 0 ||
        n.metrics.axis != Axis.vertical) {
      return false;
    }
    final SeedProfile? card = _cardProfile;
    if (card == null) return false;
    if (_chromeTrackedFor != card.id) {
      _chromeTracker.reset();
      _chromeTrackedFor = card.id;
    }
    final bool? hide = _chromeTracker.update(
      pixels: n.metrics.pixels,
      minExtent: n.metrics.minScrollExtent,
      maxExtent: n.metrics.maxScrollExtent,
      delta: n.scrollDelta ?? 0,
    );
    if (hide == null) return false;
    final String? next = hide ? card.id : null;
    if (next != _chromeHiddenFor) setState(() => _chromeHiddenFor = next);
    return false;
  }

  /// Cuenta al shell si la cabecera está plegada, solo cuando cambia.
  void _reportChrome() {
    final bool hidden = _chromeHidden;
    if (hidden == _chromeHiddenReported) return;
    _chromeHiddenReported = hidden;
    widget.onChromeHiddenChanged?.call(hidden);
  }

  /// Aviso de ubicación. Explica QUÉ pasa y ofrece la acción que lo arregla:
  /// sin él, quien tenía el permiso denegado (o una ubicación de hace meses) veía
  /// un feed de otra ciudad sin ninguna pista de por qué.
  Widget _locationBanner() {
    final String message;
    final String action;
    final IconData icon;
    switch (_locationNotice) {
      case LocationNotice.permissionAskable:
        // No dice "te enseñamos gente de tu país, no de tu zona": eso solo es
        // verdad si NO hay coordenadas guardadas, y este aviso también sale con
        // coordenadas buenas (en iOS, "Permitir una vez" vuelve como
        // notDetermined en el arranque siguiente). Afirmar algo falso para
        // mendigar un permiso es peor que no avisar.
        message = 'Sin permiso de ubicación no podemos mantener tu zona al día';
        action = 'Activar';
        icon = Icons.location_off_rounded;
        break;
      case LocationNotice.permissionBlocked:
        message = 'La ubicación está bloqueada para Attra';
        action = 'Ajustes';
        icon = Icons.location_disabled_rounded;
        break;
      case LocationNotice.serviceDisabled:
        // En iOS el botón NO puede llevar al interruptor global: el plugin mapea
        // `openLocationSettings` y `openAppSettings` al MISMO destino (los
        // ajustes de Attra), donde ese interruptor no está. Se dice la ruta en
        // vez de prometer un atajo que no existe.
        message = defaultTargetPlatform == TargetPlatform.iOS
            ? 'Ubicación apagada: Ajustes › Privacidad y seguridad › Localización'
            : 'La ubicación del dispositivo está apagada';
        action = 'Ajustes';
        icon = Icons.location_disabled_rounded;
        break;
      case LocationNotice.stale:
        message = 'Tu ubicación puede estar desactualizada';
        action = 'Actualizar';
        icon = Icons.my_location_rounded;
        break;
      case LocationNotice.none:
        return const SizedBox.shrink();
    }
    return Material(
      color: context.colors.accent.withValues(alpha: 0.12),
      child: InkWell(
        onTap: _locationRefreshing ? null : _onLocationNoticeTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 16, color: context.colors.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                      color: context.colors.accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 13),
                ),
              ),
              if (_locationRefreshing)
                SizedBox(
                  width: 14,
                  height: 14,
                  child: AttraSpinner(color: context.colors.accent),
                )
              else
                Text(action,
                    style: TextStyle(
                        color: context.colors.accent,
                        fontWeight: FontWeight.w700,
                        fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }

  /// Aviso de que el feed ha tenido que ignorar el país declarado para no
  /// quedarse vacío. Sin explicación, ver perfiles de otro país parece un error
  /// (y un feed vacío, un feed roto).
  Widget _countryFallbackBanner() {
    final Color color = context.colors.textSecondary;
    final String country = (widget.user?.countryName ?? '').trim();
    return Material(
      color: color.withValues(alpha: 0.10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        child: Row(
          children: <Widget>[
            Icon(Icons.travel_explore_rounded, size: 16, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                country.isEmpty
                    ? 'No hay nadie de tu país en tu zona: te enseñamos gente de alrededor'
                    : 'No hay nadie de $country en tu zona: te enseñamos gente de alrededor',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: color, fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Aviso de que el mazo son perfiles de MUESTRA de otros lugares porque en tu
  /// zona todavía no hay nadie. Sin él parecerían gente de alrededor.
  Widget _sampleFallbackBanner() {
    final Color color = context.colors.textSecondary;
    return Material(
      color: color.withValues(alpha: 0.10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        child: Row(
          children: <Widget>[
            Icon(Icons.public_rounded, size: 16, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Aún no hay nadie en tu zona: te enseñamos perfiles de ejemplo '
                'de otros lugares',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: color, fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Viaje guardado que NO cuenta porque el plan ya no lo incluye. Sin esto el
  /// usuario seguía viendo "De viaje en Cádiz" con el feed de casa (o al revés)
  /// y no sabía por qué. El toque abre la hoja, que deja apagarlo sin plan.
  Widget _travelPausedBanner() {
    final Color color = context.colors.textSecondary;
    return Material(
      color: color.withValues(alpha: 0.10),
      child: InkWell(
        onTap: widget.onOpenTravel,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: <Widget>[
              Icon(Icons.flight_land_rounded, size: 16, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Modo viajes en pausa: tu plan ya no lo incluye. Ves tu zona.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: color, fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
              Text('Gestionar',
                  style: TextStyle(
                      color: color, fontWeight: FontWeight.w700, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }

  /// Viajando no había nadie en el radio del destino y se ha ampliado a
  /// [TravelScope.widenedRadiusKm]: se dice, para que nadie crea que la gente a
  /// 150 km "es de Cádiz".
  Widget _travelWidenedBanner() {
    final Color color = context.colors.textSecondary;
    final String city = (widget.user?.travelCity ?? '').trim();
    final String where =
        city.isNotEmpty ? city : (widget.user?.travelCountry ?? '').trim();
    return Material(
      color: color.withValues(alpha: 0.10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        child: Row(
          children: <Widget>[
            Icon(Icons.travel_explore_rounded, size: 16, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Poca gente cerca de $where: te enseñamos hasta '
                '${TravelScope.widenedRadiusKm} km',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: color, fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Banner cuando estás de viaje: indica el destino y permite volver.
  Widget _travelBanner() {
    final String label = widget.user?.travelLabel ?? '';
    return Material(
      color: context.colors.accent.withValues(alpha: 0.12),
      child: InkWell(
        onTap: widget.onOpenTravel,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: <Widget>[
              Icon(Icons.flight_takeoff_rounded,
                  size: 16, color: context.colors.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label.isEmpty ? 'Estás de viaje' : 'De viaje en $label',
                  style: TextStyle(
                      color: context.colors.accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 13),
                ),
              ),
              Text('Cambiar',
                  style: TextStyle(
                      color: context.colors.accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }

  /// Quita las búsquedas IA (foto de referencia + descripción) y recarga. Es la
  /// salida que antes no existía: con el filtro IA puesto el feed se quedaba en
  /// blanco y no había forma de desactivarlo desde el propio feed.
  void _clearAiSearch() {
    setState(() {
      _filters =
          _filters.copyWith(sortByVisualReference: false, promptQuery: '');
      _aiSearch = null;
    });
    _load();
  }

  /// Banner permanente cuando hay una búsqueda IA pedida: dice QUÉ filtro está
  /// activo (o que no se está aplicando) y permite quitarlo de un toque.
  Widget _aiSearchBanner(_AiSearchState ai) {
    final ThemeData theme = Theme.of(context);
    final bool inactive = ai.status == _AiSearchStatus.notEntitled;
    // Resultado incompleto: el aviso va en el mismo banner, en color de
    // advertencia, porque es lo único que separa "esto es todo" de "esto es lo
    // que ha dado tiempo a mirar".
    final bool partial = ai.status == _AiSearchStatus.partial;
    // "Sólo datos declarados" también es un resultado degradado, así que se
    // pinta con el mismo color de aviso que el incompleto.
    final bool degraded = partial || ai.visualOff;
    final Color color = inactive
        ? context.colors.textSecondary
        : degraded
            ? theme.colorScheme.tertiary
            : theme.colorScheme.primary;
    // El NÚMERO es lo que hace creíble el aviso: "no ha podido con todo el
    // mundo" suena a excusa; "faltan 15 perfiles" es un hecho comprobable.
    final String missing =
        ai.skipped > 0 ? ' Faltan ${ai.skipped} perfiles por analizar.' : '';
    final String text = inactive
        ? 'Filtro IA guardado (${ai.label}): no está disponible en esta cuenta'
        : ai.visualOff
            ? 'Búsqueda IA a medias (${ai.label}): no se ha podido analizar el '
                'texto, así que el orden sale sólo de los datos del perfil.'
            : partial
                ? 'Búsqueda IA incompleta (${ai.label}).$missing '
                    'Recarga para completarla.'
                : 'Búsqueda IA activa: ${ai.label}';
    return Material(
      color: color.withValues(alpha: 0.10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(degraded ? Icons.error_outline : Icons.auto_awesome,
                    size: 16, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w700,
                        fontSize: 13),
                  ),
                ),
                // Si el resultado está incompleto, lo útil es REINTENTAR (el fallo
                // de cuota es transitorio y los candidatos que fallaron no se han
                // marcado como consultados, así que la recarga vuelve a pedirlos).
                if (degraded)
                  TextButton(
                    onPressed: _load,
                    child: const Text('Reintentar'),
                  ),
                TextButton(
                  onPressed: _clearAiSearch,
                  child: const Text('Quitar'),
                ),
              ],
            ),
            // QUÉ HA ENTENDIDO la IA de la frase. El backend ya lo mandaba y el
            // cliente lo tiraba, así que el usuario veía "Búsqueda IA activa" y
            // nada más: no podía saber que "majo" se había leído como "empático"
            // ni que una palabra suya se había ignorado. Enseñarlo es lo que le
            // permite corregir la frase en vez de rendirse.
            if (!inactive && ai.signals.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 24, right: 8, bottom: 2),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: <Widget>[
                    Text('He buscado:',
                        style: TextStyle(
                            color: color.withValues(alpha: 0.85),
                            fontSize: 11,
                            fontWeight: FontWeight.w600)),
                    for (final String tag in ai.signals)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          child: Text(tag,
                              style: TextStyle(
                                  color: color,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700)),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Estado vacío cuando la causa es la búsqueda IA: explica el motivo real
  /// (nadie encaja / motor caído / error) y ofrece quitar el filtro.
  Widget _aiEmptyState(_AiSearchState ai) {
    final bool byPrompt = ai.byPrompt;
    final String what =
        byPrompt ? 'tu descripción (${ai.label})' : 'tu foto de referencia';
    final String message;
    switch (ai.status) {
      case _AiSearchStatus.noMatches:
        // Si se sabe QUÉ se entendió, se dice: "no encaja nadie" es mucho más
        // útil cuando el usuario puede ver que su "majo" se leyó como "empático"
        // y que el filtro exige datos que casi nadie rellena.
        final String understood =
            ai.signals.isEmpty ? '' : ' He buscado: ${ai.signals.join(' · ')}.';
        message = byPrompt
            ? 'Ninguno de los perfiles disponibles encaja con $what.$understood Prueba con una descripción menos específica o quita el filtro para ver el feed completo.'
            : 'Ninguno de los perfiles disponibles se parece lo suficiente a $what. Quita el filtro para ver el feed completo.';
        break;
      case _AiSearchStatus.unavailable:
        message =
            'La búsqueda IA no está disponible ahora mismo, así que no ha podido devolver resultados. Tu feed está vacío por este filtro, no porque no haya gente.';
        break;
      case _AiSearchStatus.failed:
        message =
            'La búsqueda IA ha fallado (puede ser la conexión). Tu feed está vacío por este filtro, no porque no haya gente.';
        break;
      case _AiSearchStatus.partial:
        // Se llega aquí si la IA sólo pudo analizar a una parte y NINGUNO de
        // esos superó el umbral. No se puede afirmar que nadie encaje: no se ha
        // mirado a todo el mundo.
        message = ai.skipped > 0
            ? 'La IA no ha podido analizar a ${ai.skipped} perfiles (suele ser '
                'cuota del motor, y se recupera solo). De los que sí ha podido '
                'mirar, ninguno encaja con $what. Reintenta antes de dar el '
                'filtro por malo.'
            : 'La IA no ha podido analizar a todos los perfiles (suele ser cuota '
                'del motor, y se recupera solo). De los que sí ha podido mirar, '
                'ninguno encaja con $what. Reintenta antes de dar el filtro por malo.';
        break;
      case _AiSearchStatus.ok:
      case _AiSearchStatus.notEntitled:
        message =
            'Tienes una búsqueda IA activa filtrando el feed. Quítala para ver el resto de perfiles.';
        break;
    }
    return _FeedEndState(
      icon: Icons.filter_alt_off_rounded,
      title: 'El filtro IA ha dejado el feed vacío',
      message: message,
      primaryLabel: 'Quitar el filtro IA',
      onPrimary: _clearAiSearch,
      secondaryLabel: 'Reintentar',
      onSecondary: _load,
    );
  }

  /// Muestra el acceso a grupos en el feed cuando el usuario está en un modo
  /// social (amistad / ambas / planes en grupo). En modo grupos el feed de
  /// personas queda vacío, así que este acceso es la vía a los grupos.
  bool get _showGroupsBanner {
    if (widget.onOpenGroups == null) return false;
    final IntentMode mode = widget.user?.intentMode ?? IntentMode.dating;
    return mode.isSocial || mode.isBoth;
  }

  Widget _groupsBanner() {
    final ThemeData theme = Theme.of(context);
    final bool groupsMode = widget.user?.intentMode.isGroups ?? false;
    return Material(
      color: theme.colorScheme.primary.withValues(alpha: 0.10),
      child: InkWell(
        onTap: widget.onOpenGroups,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: <Widget>[
              Icon(Icons.groups_rounded,
                  size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  groupsMode
                      ? 'Estás en modo Planes en grupo. Descubre grupos aquí'
                      : 'Grupos y planes por intereses',
                  style: TextStyle(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13),
                ),
              ),
              Icon(Icons.chevron_right, color: theme.colorScheme.primary),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final _AiSearchState? ai = _aiSearch;
    // El visor a ciegas es una vista del estado del feed, no un estado aparte:
    // se resincroniza en cada frame para que like, pase, rewind, bloqueo,
    // historia caducada y anuncio le lleguen sin rutas paralelas.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncBlindWall();
      _reportChrome();
    });
    final bool chromeHidden = _chromeHidden;
    final bool travelEffective = _travelEffective;
    final List<Widget> banners = <Widget>[
      if (travelEffective) _travelBanner(),
      if (!travelEffective && (widget.user?.isTraveling ?? false))
        _travelPausedBanner(),
      if (travelEffective && _travelWidened) _travelWidenedBanner(),
      // Va después del de viaje porque viajando no se enseña (la política
      // devuelve `none`): el feed del destino es intencionado, no un fallo.
      if (_locationNotice != LocationNotice.none) _locationBanner(),
      if (_countryFallback) _countryFallbackBanner(),
      if (_sampleFallback) _sampleFallbackBanner(),
      // Aviso siempre visible del filtro IA: sin él, el usuario no tenía
      // ninguna pista de que una búsqueda IA le estaba recortando el feed.
      if (ai != null) _aiSearchBanner(ai),
      if (_showGroupsBanner) _groupsBanner(),
    ];
    // La portada y su carga ocupan toda la pantalla y llevan la cabecera encima.
    final bool headerInside = widget.violetCover &&
        banners.isEmpty &&
        (_showsSkeleton || _cardProfile != null);
    return Column(
      children: <Widget>[
        if (!widget.violetCover)
          FeedTopBar(
            collapsed: chromeHidden,
            title: _cardProfile?.displayName ?? '',
            filters: _filterBar(),
          )
        else if (!headerInside)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _violetHeader(onPhoto: false),
          ),
        // La barra de arriba ya ha consumido la zona de estado: sin quitarla
        // aquí, el SafeArea de la ficha la volvía a sumar y dejaba un hueco.
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: !headerInside,
            child: Column(
              children: <Widget>[
                // Los avisos se pliegan con los filtros: al leer una ficha
                // también son ruido, y vuelven en cuanto se sube.
                if (banners.isNotEmpty)
                  FeedCollapsible(
                    collapsed: chromeHidden,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: banners,
                    ),
                  ),
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onCardScroll,
                    child: _buildContent(context, showHeader: banners.isEmpty),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContent(BuildContext context, {required bool showHeader}) {
    // Con el muro activo, el pool no vale de nada hasta que llegan las
    // historias: pintarlo antes enseñaría un instante el feed de PERFILES, que
    // es justo lo que el "a ciegas" evita. Mientras el flag remoto no ha
    // contestado tampoco se puede pintar: `_storyWallActive` es false hasta
    // entonces, así que si el pool ganaba la carrera se enseñaba la ficha
    // completa (bio, trabajo, estudios, altura, verificación, distancia).
    if (_showsSkeleton) {
      if (!widget.violetCover) return const AttraProfileCardSkeleton();
      return VioletCoverSkeleton(
        header: _violetHeader(
          showBrand: showHeader,
          // Mismos botones, apagados: la cabecera no se mueve al llegar la ficha.
          tools: const Row(mainAxisSize: MainAxisSize.min, children: [
            AttraCircleIconButton(
              tooltip: 'Deshacer',
              onPressed: null,
              icon: Icon(Icons.replay_rounded, color: Colors.white38, size: 22),
            ),
            SizedBox(width: 4),
            AttraCircleIconButton(
              tooltip: 'Reportar o bloquear',
              onPressed: null,
              icon: Icon(Icons.more_horiz, color: Colors.white38, size: 22),
            ),
          ]),
        ),
      );
    }
    if (_error != null) {
      return AttraEmptyState(
        icon: Icons.error_outline,
        title: 'Algo salió mal',
        message: _error!,
        actionLabel: 'Reintentar',
        onAction: _load,
      );
    }
    // Sin perfiles disponibles O ya vistos todos: mismo estado permanente. NO
    // se reinicia el indice (los perfiles vistos no deben reaparecer); solo
    // "Recargar" vuelve a consultar y re-excluye lo ya likeado/pasado/matcheado.
    if (_profiles.isEmpty || _index >= _profiles.length) {
      final Widget empty = _exhaustedContent(context);
      // El feed se acaba justo DESPUÉS de un gesto, así que aquí es donde más
      // falta hace poder deshacerlo... y es justo donde ya no hay tarjeta que
      // lleve el botón. Además "Recargar" borra el historial (el pool es otro),
      // o sea que sin esto la última marcha atrás se perdía sin usarse.
      //
      // Free NO puede deshacer, pero SÍ guarda el gesto, y esta es la pantalla
      // donde más tiempo pasa: la franja sale también bloqueada (lleva al
      // paywall) siempre que haya un gesto real detrás. Lo que se oculta es el
      // estado vacío, que solo podría decir "no queda nada" y sería ruido.
      final RewindState rewind = _rewindState;
      final bool hayGesto = rewind.canUndo ||
          (rewind.status == RewindStatus.locked && rewind.history.isNotEmpty);
      if (!hayGesto) return empty;
      return Column(
        children: <Widget>[
          Expanded(child: empty),
          SafeArea(top: false, child: _rewindStrip()),
        ],
      );
    }

    // Ad card nativa intercalada (cada N perfiles, solo si adsEnabled).
    if (_pendingAd) {
      return SafeArea(
        child: FeedNativeAdCard(
          onContinue: () {
            if (mounted) setState(() => _pendingAd = false);
          },
        ),
      );
    }

    final SeedProfile profile = _profiles[_index];
    final bool likedMe = _likedMeUids.contains(profile.id);
    // En el muro la tarjeta es la PILA de historias de esa persona; fuera del
    // muro (flag apagado) sigue siendo la tarjeta de perfil de siempre.
    final List<Story> stories = _storyWallActive
        ? (_storiesByOwner[profile.id] ?? const <Story>[])
        : const <Story>[];
    final lat = _effectiveLat;
    final lng = _effectiveLng;
    final distance = lat != null &&
            lng != null &&
            profile.lat != null &&
            profile.lng != null &&
            !_travelEffective &&
            _aiSearch == null
        ? 'a unos ${LocationRefreshPolicy.distanceKm(lat, lng, profile.lat!, profile.lng!).round().clamp(1, 20038)} km'
        : '';
    return SafeArea(
      top: false,
      bottom: false,
      child: AttraContentFrame(
        child: AnimatedPadding(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: widget.violetCover && stories.isEmpty
              ? EdgeInsets.zero
              : const EdgeInsets.all(8),
          child: _SwipeCard(
            shared: _sharedInterestsWith(profile),
            key: const ValueKey<String>('feed-swipe-card'),
            distance: distance,
            onSuperLike: () => _onSuperAttra(profile),
            onExpand: () => widget.metrics?.log(
                FeedMetricsService.profileOpened,
                uid: _uid,
                targetUid: profile.id),
            violetCover: widget.violetCover,
            callsOnly: _callsOnly,
            header: _violetHeader(
              showBrand: showHeader,
              tools: Row(mainAxisSize: MainAxisSize.min, children: [
                _RewindCardButton(
                  state: _rewindState,
                  busy: _rewinding,
                  waiting: _sending > 0,
                  onPressed: _onRewind,
                ),
                const SizedBox(width: 4),
                _SafetyCardButton(onPressed: () => _openSafetyMenu(profile)),
              ]),
            ),
            profile: profile,
            likedMe: likedMe,
            stories: stories,
            storySeen: _ownerStoriesSeen(profile.id),
            onOpenStory: _openBlindViewer,
            resetToken: _cardResetToken,
            // Marcha atrás en la propia tarjeta: es donde se da el like y el pase
            // cuando el muro está apagado.
            rewind: _rewindState,
            rewinding: _rewinding,
            // Con un gesto en vuelo el botón espera (no gira): deshacer antes de
            // que el like esté escrito lo dejaría enviado para siempre.
            pendingSend: _sending > 0,
            onRewind: _onRewind,
            onBeforeLike: () async => !await _pendingBlocks(isAttra: false),
            onLike: () => _onLikeProfile(profile),
            onPass: () => _onPass(profile),
            onRespondToPhoto: (
              AdditionalPhoto photo,
              PhotoResponseKind kind,
            ) =>
                _onRespondToPhoto(profile, photo, kind),
            onRespondToPrompt: (PublicPrompt prompt) =>
                _onRespondToPrompt(profile, prompt),
            onSafetyMenu: () => _openSafetyMenu(profile),
          ),
        ),
      ),
    );
  }

  /// Franja de marcha atrás para cuando NO hay tarjeta (feed agotado).
  ///
  /// Solo sale si hay un gesto guardado detrás (lo decide quien la pinta): en el
  /// estado vacío un botón que solo sirve para decir "no queda nada" es ruido.
  Widget _rewindStrip() {
    final RewindState state = _rewindState;
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: OutlinedButton.icon(
        key: const ValueKey<String>('feed-rewind-strip'),
        onPressed: (_rewinding || _sending > 0) ? null : _onRewind,
        icon: const Icon(Icons.replay_rounded, size: 18),
        label: Text(state.hint),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(44),
          foregroundColor: theme.colorScheme.primary,
        ),
      ),
    );
  }

  /// Estado permanente de "no hay (más) perfiles". Sale de [_buildContent] para
  /// poder colgarle debajo la marcha atrás sin repetir sus seis ramas.
  Widget _exhaustedContent(BuildContext context) {
    // El stream de historias se cayó antes de traer nada: el muro no está
    // vacío, es que no se ha podido leer. Va lo PRIMERO porque cualquier otro
    // mensaje de aquí (filtro IA, "nadie está contando nada") culparía a quien
    // no es y encima ofrecía un botón que no arreglaba nada.
    if (_storyWallActive && _storiesUnavailable && _storiesByOwner.isEmpty) {
      return AttraEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'No hemos podido cargar las historias',
        message:
            'Puede ser la conexión. Lo reintentamos solos cada pocos segundos; si tienes prisa, prueba tú.',
        actionLabel: 'Reintentar',
        onAction: _reloadWall,
      );
    }
    // Feed vacío CON búsqueda IA aplicada: la causa es el filtro, no la falta
    // de gente. Se explica y se ofrece quitarlo (antes: mensaje genérico).
    final _AiSearchState? ai = _aiSearch;
    // (Con `ok` o `notEntitled` la IA no es la culpable: el feed venía vacío
    // de los filtros previos o el filtro ni se aplicó → mensaje genérico.)
    if (ai != null &&
        _profiles.isEmpty &&
        ai.status != _AiSearchStatus.ok &&
        ai.status != _AiSearchStatus.notEntitled) {
      return _aiEmptyState(ai);
    }
    // Fin de la segunda vuelta: se acabaron los perfiles que pasaste.
    if (_secondRound) {
      return AttraEmptyState(
        icon: Icons.refresh_rounded,
        piece: MercuryPiece.atraccion,
        title: 'Fin de la segunda vuelta',
        message:
            'Ya has revisado a quienes pasaste. Vuelve al feed normal para descubrir gente nueva.',
        actionLabel: 'Volver al feed',
        onAction: _exitSecondRound,
      );
    }
    // Muro vacío HABIENDO gente compatible: la causa no es que no haya
    // perfiles, es que nadie ha publicado. Decirlo evita que el usuario crea
    // que sus filtros están mal puestos.
    if (_storyWallActive && _rankedPool.isNotEmpty) {
      const String wallMessage =
          'Aquí solo aparece quien tiene una historia viva: se descubre a la gente por lo que cuenta, no por su ficha. Las historias duran 72 h, así que vuelve en un rato.';
      // La segunda vuelta sigue existiendo en el muro: a quien pasaste puede
      // haberle caducado la historia que viste y haber publicado otra.
      if (_dislikedUids.isNotEmpty) {
        return _FeedEndState(
          icon: Icons.auto_stories_outlined,
          title: 'Nadie está contando nada ahora mismo',
          message: wallMessage,
          primaryLabel: 'Recargar',
          onPrimary: _reloadWall,
          secondaryLabel: 'Dar una segunda vuelta',
          onSecondary: _enterSecondRound,
        );
      }
      return AttraEmptyState(
        icon: Icons.auto_stories_outlined,
        piece: MercuryPiece.charla,
        title: 'Nadie está contando nada ahora mismo',
        message: wallMessage,
        actionLabel: 'Recargar',
        onAction: _reloadWall,
      );
    }
    // Feed vacío con pases guardados: ofrece la segunda vuelta.
    if (_dislikedUids.isNotEmpty) {
      return _FeedEndState(
        icon: Icons.replay_rounded,
        title: 'Se acabó el feed por ahora',
        message:
            '¿Quieres dar una segunda vuelta? Puedes volver a ver a las ${_dislikedUids.length} personas que pasaste, por si les das otra oportunidad.',
        primaryLabel: 'Dar una segunda vuelta',
        onPrimary: _enterSecondRound,
        secondaryLabel: 'Recargar',
        onSecondary: _reloadFeed,
      );
    }
    return AttraEmptyState(
      icon: Icons.search_off,
      piece: MercuryPiece.atraccion,
      title: 'No hay más personas por el momento',
      message:
          'Cuando entren nuevos perfiles compatibles aparecerán aquí. No volverás a ver a quien ya likeaste o pasaste.',
      actionLabel: 'Recargar',
      onAction: _reloadFeed,
    );
  }

  /// Guideline 1.2: reportar contenido objetable y bloquear usuarios abusivos
  /// desde el propio feed, sin necesidad de match ni de chat previo.
  Future<void> _openSafetyMenu(SeedProfile profile, {String? storyId}) async {
    final SafetyActionResult result = await SafetyActions.showSheet(
      context,
      matchService: widget.matchService,
      uid: profile.id,
      displayName: profile.displayName,
      storyId: storyId,
    );
    if (!mounted || result != SafetyActionResult.blocked) return;
    // Bloqueado: fuera del feed inmediatamente. No basta con sacarlo de
    // `_profiles`: el muro se recompone desde `_rankedPool` en cada snapshot de
    // historias —basta con que el propio usuario vea la siguiente, que
    // incrementa `viewsCount`— y el bloqueado volvía a aparecer segundos
    // después. Se reconstruyen las listas en vez de mutarlas porque pueden ser
    // no modificables.
    setState(() {
      _excluded = <String>{..._excluded, profile.id};
      // También en la última lectura buena: si la siguiente carga no puede
      // leer los bloqueos y se cubre con esta, el bloqueado no puede volver.
      _exclusions = _exclusions?.withBlocked(profile.id);
      _dislikedUids = <String>{..._dislikedUids}..remove(profile.id);
      _consumed.add(profile.id);
      _rankedPool = _rankedPool
          .where((SeedProfile p) => p.id != profile.id)
          .toList(growable: false);
      _applyStoryWall();
    });
    _afterWallChanged();
  }
}

class _SwipeCard extends StatefulWidget {
  final Widget header;
  final String distance;
  final VoidCallback onExpand;
  final VoidCallback onSuperLike;
  final bool violetCover;
  final bool callsOnly;
  final List<String> shared;
  const _SwipeCard({
    required this.shared,
    required this.callsOnly,
    required this.violetCover,
    required this.header,
    required this.distance,
    required this.onExpand,
    required this.onSuperLike,
    super.key,
    required this.profile,
    required this.onBeforeLike,
    required this.onLike,
    required this.onPass,
    required this.onRespondToPhoto,
    required this.onRespondToPrompt,
    required this.onSafetyMenu,
    required this.rewind,
    required this.onRewind,
    this.rewinding = false,
    this.pendingSend = false,
    this.likedMe = false,
    this.stories = const <Story>[],
    this.storySeen = false,
    this.onOpenStory,
    this.resetToken = 0,
  });

  final SeedProfile profile;
  final bool likedMe;

  /// Cambia cuando la MISMA persona vuelve a la tarjeta tras un gesto que el
  /// backend rechazó (tope diario): la tarjeta había salido volando y, sin
  /// cambio de perfil, se quedaba fuera de la pantalla.
  final int resetToken;

  /// Marcha atrás: estado (calculado por el feed) y acción. La tarjeta no sabe
  /// de planes ni de historial, solo lo pinta.
  final RewindState rewind;

  /// Hay una marcha atrás EN CURSO: el botón gira y la tarjeta deja de aceptar
  /// deslizamientos. Sin ese bloqueo, un swipe a mitad de la llamada guardaba un
  /// gesto nuevo que la respuesta del rewind descartaba en su lugar.
  final bool rewinding;

  /// Hay un like/pase saliendo todavía: el botón espera, sin girar.
  final bool pendingSend;
  final VoidCallback onRewind;

  /// Historias vivas de esta persona. Si NO está vacío, la tarjeta es la pila a
  /// ciegas del muro; si está vacío, la tarjeta de perfil de siempre (que es lo
  /// que se ve con el flag `storiesEnabled` apagado).
  final List<Story> stories;
  final bool storySeen;
  final VoidCallback? onOpenStory;

  /// Guideline 1.2: abre Reportar / Bloquear para el perfil de la tarjeta.
  final VoidCallback onSafetyMenu;
  final Future<bool> Function() onBeforeLike;
  final VoidCallback onLike;
  final VoidCallback onPass;
  final void Function(AdditionalPhoto photo, PhotoResponseKind kind)
      onRespondToPhoto;
  final void Function(PublicPrompt prompt) onRespondToPrompt;

  @override
  State<_SwipeCard> createState() => _SwipeCardState();
}

class _SwipeCardState extends State<_SwipeCard>
    with SingleTickerProviderStateMixin {
  static const double _threshold = 100;

  late final AnimationController _controller;
  Animation<double>? _animation;
  double _dx = 0;
  final ValueNotifier<int> _dragRevision = ValueNotifier<int>(0);
  late final Listenable _motion = Listenable.merge(<Listenable>[
    _controller,
    _dragRevision,
  ]);
  double _cardWidth = 360;
  bool _checkingLike = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      // La finalización despacha el gesto: Reduce Motion solo cambia el dibujo.
      animationBehavior: AnimationBehavior.preserve,
    )..addListener(() {
        final Animation<double>? anim = _animation;
        if (anim != null) {
          _dx = anim.value;
        }
      });
  }

  @override
  void didUpdateWidget(covariant _SwipeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.id != widget.profile.id ||
        oldWidget.resetToken != widget.resetToken) {
      _controller.stop();
      _dx = 0;
      _dragRevision.value++;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _dragRevision.dispose();
    super.dispose();
  }

  void _runTo(double target, {VoidCallback? onDone}) {
    _animation = Tween<double>(begin: _dx, end: target)
        .chain(CurveTween(curve: AttraMotion.enter))
        .animate(_controller);
    _controller
      ..reset()
      ..forward().whenCompleteOrCancel(() {
        if (onDone != null) {
          onDone();
        }
      });
  }

  void triggerSwipe(bool like) {
    _runTo(like ? _cardWidth * 1.6 : -_cardWidth * 1.6,
        onDone: like ? widget.onLike : widget.onPass);
  }

  Future<void> _trySwipe(bool like) async {
    if (_controller.isAnimating ||
        widget.rewinding ||
        widget.pendingSend ||
        _checkingLike) {
      return;
    }
    if (!like) {
      triggerSwipe(false);
      return;
    }
    if (_checkingLike) return;
    _checkingLike = true;
    final bool allowed = await widget.onBeforeLike();
    if (!mounted) return;
    _checkingLike = false;
    if (allowed) {
      triggerSwipe(true);
    } else {
      _runTo(0);
    }
  }

  void _passFromControl() {
    // Protege también dos activaciones antes del siguiente frame.
    if (widget.rewinding ||
        widget.pendingSend ||
        _checkingLike ||
        _controller.isAnimating) {
      return;
    }
    unawaited(_trySwipe(false));
  }

  void _onDragUpdate(DragUpdateDetails d) {
    // Mientras se deshace un gesto la tarjeta no acepta otro: la marcha atrás
    // está a punto de recolocar el muro y el like caería sobre quien no es.
    if (_checkingLike ||
        widget.rewinding ||
        widget.pendingSend ||
        _controller.isAnimating) {
      return;
    }
    final bool counted = _dx.abs() > _threshold;
    _dx += d.delta.dx;
    // Un toque al cruzar: a partir de aquí, soltar ya cuenta.
    if (!counted && _dx.abs() > _threshold) HapticFeedback.selectionClick();
    _dragRevision.value++;
  }

  void _onDragEnd(DragEndDetails d) {
    if (_controller.isAnimating || _checkingLike || widget.pendingSend) return;
    if (widget.rewinding) {
      _runTo(0);
      return;
    }
    // Un flick decidido completa el gesto aunque no haya recorrido el umbral
    // de distancia: mide la CONVICCIÓN del gesto (qué tan rápido se soltó),
    // no solo cuánto ha viajado el dedo. Antes un "zas" corto y rápido sobre
    // el centro de la tarjeta volvía al centro igual que un roce accidental;
    // ahora, como en cualquier deslizar nativo, basta con la velocidad.
    // 700 px/s es el mismo umbral que usa `Dismissible` en el propio Flutter.
    const double flingVelocity = 700;
    final double velocity = d.primaryVelocity ?? 0;
    final bool decisiveFling = velocity.abs() > flingVelocity;
    if (_dx.abs() > _threshold || decisiveFling) {
      unawaited(_trySwipe(decisiveFling ? velocity > 0 : _dx > 0));
    } else {
      _runTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        _cardWidth = constraints.maxWidth;
        // El cuerpo de la tarjeta: la PILA de historias en el muro, o el perfil
        // completo cuando el muro no está activo. El resto de la tarjeta (swipe,
        // sellos, botón de seguridad) es idéntico en ambos casos: así una misma
        // acción no se comporta distinto según lo que se esté viendo.
        final Widget body = widget.stories.isNotEmpty
            ? StoryStackCard(
                stories: widget.stories,
                displayName: widget.profile.displayName,
                age: widget.profile.age,
                likedMe: widget.likedMe,
                allSeen: widget.storySeen,
                onTap: widget.onOpenStory ?? () {},
              )
            : !widget.violetCover
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                      // Realce editorial para quien te dio like: borde limpio, sin
                      // convertir una señal relacional en una alerta roja.
                      border: widget.likedMe
                          ? Border.all(color: context.colors.accent, width: 2)
                          : null,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                      child: Material(
                        color: Theme.of(context).colorScheme.surface,
                        child: _ProfileDetail(
                          profile: widget.profile,
                          likedMe: widget.likedMe,
                          // El aro de "tiene historia" sobre la foto de perfil
                          // pertenecía al mundo anterior (tira de stories + feed de
                          // perfiles). Aquí ya no puede darse: si hay historias, la
                          // tarjeta es la pila, no este perfil.
                          hasStory: false,
                          storySeen: widget.storySeen,
                          onOpenStory: widget.onOpenStory,
                          readOnly: widget.callsOnly,
                          onRespondToPhoto: widget.onRespondToPhoto,
                          onRespondToPrompt: widget.onRespondToPrompt,
                        ),
                      ),
                    ),
                  )
                : VioletCover(
                    shared: widget.shared,
                    key: ValueKey(widget.profile.id),
                    person: widget.profile,
                    distance: widget.distance,
                    likedMe: widget.likedMe,
                    onExpand: widget.onExpand,
                    onSuperLike: widget.onSuperLike,
                    header: widget.header,
                    busy: widget.pendingSend || widget.rewinding,
                    onLike: () => _trySwipe(true),
                    onPass: _passFromControl,
                    onPrompt: widget.onRespondToPrompt,
                    onSafety: widget.onSafetyMenu,
                    details: (page) => Scaffold(
                      appBar: AppBar(
                          title: Text(widget.profile.displayName),
                          actions: [
                            _SafetyCardButton(onPressed: widget.onSafetyMenu)
                          ]),
                      body: SafeArea(
                          child: _ProfileDetail(
                        profile: widget.profile,
                        likedMe: widget.likedMe,
                        hasStory: false,
                        storySeen: widget.storySeen,
                        onOpenStory: widget.onOpenStory,
                        readOnly: true,
                        onRespondToPhoto: widget.onRespondToPhoto,
                        onRespondToPrompt: widget.onRespondToPrompt,
                      )),
                    ),
                  );

        return AnimatedBuilder(
          animation: _motion,
          child: AttraStateTransition(
            key: const ValueKey<String>('feed-motion-content'),
            value: widget.profile.id,
            duration: const Duration(milliseconds: 160),
            offset: const Offset(0, .008),
            child: body,
          ),
          builder: (BuildContext context, Widget? stableBody) {
            final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
            final double visualDx = reduceMotion ? 0 : _dx;
            final double angle = (visualDx / _cardWidth) * 0.25;
            final double pull = visualDx / _threshold;
            final bool canPass = !widget.rewinding &&
                !widget.pendingSend &&
                !_checkingLike &&
                !_controller.isAnimating;

            // Drag SOLO horizontal -> el scroll vertical interno sigue funcionando.
            final Widget card = GestureDetector(
              onHorizontalDragUpdate: _onDragUpdate,
              onHorizontalDragEnd: _onDragEnd,
              child: Transform.translate(
                offset: Offset(visualDx, 0),
                child: Transform.rotate(
                  angle: angle,
                  child: Stack(
                    children: <Widget>[
                      stableBody!,
                      // Guideline 1.2: acceso permanente a Reportar / Bloquear
                      // sobre la propia tarjeta del feed. La marcha atrás va a su
                      // lado y NO abajo a la izquierda: ahí la tarjeta ya tiene el
                      // botón de Attra a la foto y el badge de "te dio like" ocupa
                      // la esquina de arriba.
                      if (widget.stories.isNotEmpty || !widget.violetCover)
                        Positioned(
                          top: 12,
                          right: 12,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              AttraGlassPillButton(
                                key: const ValueKey<String>(
                                    'feed-pass-profile-button'),
                                label: 'Pasar',
                                onPressed: canPass ? _passFromControl : null,
                              ),
                              const SizedBox(width: 8),
                              _RewindCardButton(
                                state: widget.rewind,
                                busy: widget.rewinding,
                                waiting: widget.pendingSend,
                                onPressed: widget.onRewind,
                              ),
                              const SizedBox(width: 8),
                              _SafetyCardButton(onPressed: widget.onSafetyMenu),
                            ],
                          ),
                        ),
                      Positioned(
                        top: 24,
                        left: 20,
                        child: AttraSwipeSign(pull: pull.clamp(0, 1)),
                      ),
                      Positioned(
                        top: 24,
                        right: 20,
                        child: AttraSwipeSign(pull: pull.clamp(-1, 0)),
                      ),
                    ],
                  ),
                ),
              ),
            );
            return card;
          },
        );
      },
    );
  }
}

/// Marcha atrás en la tarjeta del feed.
///
/// SIEMPRE visible, en los tres tramos:
/// - Free: dorado (como el Attra), porque es el gancho. Al pulsarlo cuenta qué
///   da cada plan y abre el paywall; no se pinta apagado porque un botón gris
///   que no responde parece un fallo, no una función de pago.
/// - Plus/Pro con algo guardado: blanco y con contador cuando hay más de uno.
/// - Plus/Pro sin nada: atenuado, pero SIGUE respondiendo para poder decir que
///   no queda nada que deshacer.
class _RewindCardButton extends StatelessWidget {
  const _RewindCardButton({
    required this.state,
    required this.onPressed,
    this.busy = false,
    this.waiting = false,
  });

  final RewindState state;
  final VoidCallback onPressed;

  /// Deshaciendo ahora mismo: gira.
  final bool busy;

  /// Esperando a que el gesto anterior llegue al servidor: no responde, pero
  /// tampoco gira (no hay nada que el usuario haya pedido todavía).
  final bool waiting;

  @override
  Widget build(BuildContext context) {
    final bool locked = state.status == RewindStatus.locked;
    final bool empty = state.status == RewindStatus.empty;
    final Color color = locked
        ? AppColors.gold
        : empty
            ? Colors.white38
            : Colors.white;
    final String? counter = state.counterLabel;
    // El círculo oscuro + el escalado al tacto los da AttraCircleIconButton;
    // aquí solo queda el contador, que sigue siendo un badge aparte encima.
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        AttraCircleIconButton(
          key: const ValueKey<String>('feed-rewind-button'),
          tooltip: state.hint,
          onPressed: (busy || waiting) ? null : onPressed,
          icon: busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: AttraSpinner(color: Colors.white),
                )
              : Icon(Icons.replay_rounded, color: color, size: 22),
        ),
        if (counter != null)
          Positioned(
            right: 2,
            top: 2,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  counter,
                  style: const TextStyle(
                    color: AppColors.black,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Botón de seguridad de la tarjeta del feed: da acceso a Reportar y Bloquear
/// sin necesidad de match previo (App Store Guideline 1.2).
class _SafetyCardButton extends StatelessWidget {
  const _SafetyCardButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AttraCircleIconButton(
      key: const ValueKey<String>('feed-safety-button'),
      tooltip: 'Reportar o bloquear',
      onPressed: onPressed,
      icon: const Icon(Icons.more_horiz, color: Colors.white, size: 22),
    );
  }
}

/// Contenido del perfil con scroll vertical: foto principal, nota de identidad,
/// datos, bio, intereses y el resto de fotos y respuestas personales debajo.
class _ProfileDetail extends StatelessWidget {
  final bool readOnly;
  const _ProfileDetail({
    required this.readOnly,
    required this.profile,
    required this.onRespondToPhoto,
    required this.onRespondToPrompt,
    this.likedMe = false,
    this.hasStory = false,
    this.storySeen = false,
    this.onOpenStory,
  });

  final SeedProfile profile;
  final bool likedMe;
  final bool hasStory;
  final bool storySeen;
  final VoidCallback? onOpenStory;
  final void Function(AdditionalPhoto photo, PhotoResponseKind kind)
      onRespondToPhoto;
  final void Function(PublicPrompt prompt) onRespondToPrompt;

  /// Fotos del perfil: la PRINCIPAL (photoUrl) primero y luego las adicionales
  /// (sin duplicar). Así la foto principal siempre se ve.
  List<AdditionalPhoto> get _photos {
    final List<AdditionalPhoto> out = <AdditionalPhoto>[];
    if (profile.photoUrl.isNotEmpty) {
      out.add(AdditionalPhoto(
          url: profile.photoUrl, storagePath: '', source: 'primary', order: 0));
    }
    for (final AdditionalPhoto p in profile.photos) {
      if (p.url.isNotEmpty && p.url != profile.photoUrl) out.add(p);
    }
    return out;
  }

  List<Widget> _interleavedMediaItems(
    List<AdditionalPhoto> photos,
    List<PublicPrompt> prompts,
  ) {
    final List<Widget> items = <Widget>[];
    int promptIndex = 0;

    for (final AdditionalPhoto photo in photos) {
      items.add(Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xl),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          child: _PhotoWithAction(
            photo: photo,
            name: profile.displayName,
            onRespond: readOnly ? null : onRespondToPhoto,
          ),
        ),
      ));

      if (promptIndex < prompts.length) {
        final PublicPrompt prompt = prompts[promptIndex];
        items.add(Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: _PromptCard(
            prompt: prompt,
            onRespond: readOnly ? null : () => onRespondToPrompt(prompt),
          ),
        ));
        promptIndex++;
      }
    }

    while (promptIndex < prompts.length) {
      final PublicPrompt prompt = prompts[promptIndex];
      items.add(Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: _PromptCard(
          prompt: prompt,
          onRespond: readOnly ? null : () => onRespondToPrompt(prompt),
        ),
      ));
      promptIndex++;
    }

    return items;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<AdditionalPhoto> photos = _photos;
    final AdditionalPhoto? primary = photos.isNotEmpty ? photos.first : null;
    final List<AdditionalPhoto> restPhotos = photos.skip(1).toList();
    final String ageText = profile.age != null ? ', ${profile.age}' : '';
    final String place = <String>[profile.city, profile.country]
        .where((String s) => s.isNotEmpty)
        .join(', ');
    final String work = <String>[profile.jobTitle, profile.company]
        .where((String s) => s.isNotEmpty)
        .join(' · ');

    return ListView(
      // Una clave por perfil: la tarjeta del feed se reutiliza entre fichas y,
      // sin esto, la siguiente persona heredaba el scroll de la anterior y
      // aparecía a media ficha (y con la cabecera ya plegada).
      key: ValueKey<String>('feed-profile-scroll-${profile.id}'),
      padding: EdgeInsets.zero,
      children: <Widget>[
        // La fotografía y la nota personal comparten el mismo objeto, sin
        // superponer el nombre a la imagen ni a sus acciones.
        ClipRRect(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          child: _PhotoWithAction(
            photo: primary,
            name: profile.displayName,
            onRespond: readOnly ? null : onRespondToPhoto,
            hasStory: hasStory,
            storySeen: storySeen,
            onOpenStory: onOpenStory,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg, AppSpacing.xl, AppSpacing.lg, AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  '${profile.displayName}$ageText',
                  style: theme.textTheme.headlineLarge,
                ),
              ),
              if (place.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Text(place, style: theme.textTheme.bodyMedium),
              ],
              if (profile.traveling || likedMe) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.sm,
                  children: <Widget>[
                    if (profile.traveling) const _TravelingChip(),
                    if (likedMe) const _LikedYouBadge(),
                  ],
                ),
              ],
            ],
          ),
        ),
        // Panel de datos.
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (work.isNotEmpty)
                _DetailRow(icon: Icons.work_outline, text: work),
              if (profile.orientation.isNotEmpty)
                _DetailRow(
                  icon: Icons.favorite_border,
                  text: profile.orientation.map(_orientationLabel).join(', '),
                ),
              if (profile.bio.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.xl),
                const AttraSectionHeading(title: 'Sobre mí'),
                const SizedBox(height: AppSpacing.md),
                Text(profile.bio, style: theme.textTheme.bodyLarge),
              ],
              if (profile.interests.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.xl),
                const AttraSectionHeading(title: 'Intereses'),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: profile.interests
                      .map((String i) => Chip(
                            label: Text(i),
                            backgroundColor: context.colors.surfaceHigh,
                            side: BorderSide.none,
                          ))
                      .toList(growable: false),
                ),
              ],
            ],
          ),
        ),
        // Resto de fotos con prompts intercalados, cada pieza respondible.
        ..._interleavedMediaItems(restPhotos, profile.profilePrompts),
        const SizedBox(height: 24),
      ],
    );
  }
}

/// Nota de prompt en el perfil: pregunta secundaria, respuesta protagonista y
/// botón para responder (like/Attra con comentario).
class _PromptCard extends StatelessWidget {
  const _PromptCard({required this.prompt, required this.onRespond});

  final PublicPrompt prompt;
  final VoidCallback? onRespond;

  @override
  Widget build(BuildContext context) {
    return AttraPromptNote(
      question: prompt.question,
      answer: prompt.answer,
      trailing: onRespond == null
          ? null
          : IconButton.filledTonal(
              key: ValueKey<String>('feed-prompt-respond-${prompt.id}'),
              tooltip: 'Responder a esta pregunta',
              onPressed: onRespond,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: const Icon(Icons.favorite_border_rounded),
            ),
    );
  }
}

/// Foto + boton flotante "Responder" (abre el sheet de like/Attra a esa foto).
class _PhotoWithAction extends StatelessWidget {
  const _PhotoWithAction({
    required this.photo,
    required this.name,
    required this.onRespond,
    this.hasStory = false,
    this.storySeen = false,
    this.onOpenStory,
  });

  final AdditionalPhoto? photo;
  final String name;
  final void Function(AdditionalPhoto photo, PhotoResponseKind kind)? onRespond;
  final bool hasStory;
  final bool storySeen;
  final VoidCallback? onOpenStory;

  @override
  Widget build(BuildContext context) {
    final AdditionalPhoto? p = photo;
    final String photoId = p == null
        ? ''
        : p.storagePath.isNotEmpty
            ? p.storagePath
            : p.url;
    return Stack(
      children: <Widget>[
        _PhotoBox(
          url: p?.url ?? '',
          name: name,
          hasStory: hasStory,
          storySeen: storySeen,
          onOpenStory: onOpenStory,
        ),
        if (p != null && onRespond != null) ...<Widget>[
          Positioned(
            left: 12,
            bottom: 12,
            child: _PhotoActionButton(
              key: ValueKey<String>('feed-photo-attra-action-$photoId'),
              label: 'Enviar un Attra a esta foto',
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.black,
              onTap: () => onRespond!(p, PhotoResponseKind.attra),
              child: const Text(
                'A',
                style: TextStyle(
                  fontSize: 21,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                ),
              ),
            ),
          ),
          Positioned(
            right: 12,
            bottom: 12,
            child: _PhotoActionButton(
              key: ValueKey<String>('feed-photo-like-action-$photoId'),
              label: 'Enviar un like a esta foto',
              backgroundColor: Colors.white,
              foregroundColor: AppColors.black,
              onTap: () => onRespond!(p, PhotoResponseKind.like),
              child: const Icon(Icons.favorite_outline_rounded, size: 22),
            ),
          ),
        ],
      ],
    );
  }
}

class _PhotoActionButton extends StatelessWidget {
  const _PhotoActionButton({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onTap,
    required this.child,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: AttraPressFeedback(
            child: Material(
          color: backgroundColor,
          shape: const CircleBorder(),
          elevation: 0,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox.square(
              dimension: 48,
              child: IconTheme(
                data: IconThemeData(color: foregroundColor),
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: foregroundColor),
                  child: Center(child: child),
                ),
              ),
            ),
          ),
        )),
      ),
    );
  }
}

/// Caja de foto limpia con relación 3:4. Si el
/// perfil tiene story viva ([hasStory]) muestra un aro editorial y abre el
/// visor al pulsar.
class _PhotoBox extends StatelessWidget {
  const _PhotoBox({
    required this.url,
    required this.name,
    this.hasStory = false,
    this.storySeen = false,
    this.onOpenStory,
  });

  final String url;
  final String name;
  final bool hasStory;
  final bool storySeen;
  final VoidCallback? onOpenStory;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 3 / 4,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (url.isNotEmpty)
            Positioned.fill(
              child: AttraImage(url: url, fallbackInitial: name),
            )
          else
            _PhotoFallback(name: name),
          // Aro de tinta (sin ver) o gris (ya visto) + badge "Historia" + tap.
          if (hasStory) ...<Widget>[
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                        color: storySeen
                            ? context.colors.textMuted
                            : context.colors.accent,
                        width: 3),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 14,
              right: 14,
              child: _StoryPill(seen: storySeen),
            ),
            // Capa de toque: abre el visor sin bloquear el swipe horizontal.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: onOpenStory,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Pastilla "Historia" sobre la foto de quien tiene story viva. En gris si ya
/// se ha visto (se puede reabrir igualmente).
class _StoryPill extends StatelessWidget {
  const _StoryPill({this.seen = false});

  final bool seen;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: seen ? AppColors.brandGraphite : AppColors.brandInk,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
              seen
                  ? Icons.check_circle_outline_rounded
                  : Icons.play_circle_fill_rounded,
              color: seen ? AppColors.textSecondary : AppColors.textPrimary,
              size: 15),
          const SizedBox(width: 5),
          Text('Historia',
              style: TextStyle(
                  color: seen ? AppColors.textSecondary : AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Distintivo de viaje junto a los datos de la persona.
class _TravelingChip extends StatelessWidget {
  const _TravelingChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: context.colors.surfaceHigh,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.flight_takeoff_rounded,
              size: 16, color: context.colors.textSecondary),
          const SizedBox(width: 6),
          Text('De viaje',
              style: TextStyle(
                  color: context.colors.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _LikedYouBadge extends StatelessWidget {
  const _LikedYouBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: context.colors.surfaceHigh,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.favorite_rounded,
              size: 16, color: context.colors.textPrimary),
          const SizedBox(width: 6),
          Text(
            'Te ha dado like',
            style: TextStyle(
              color: context.colors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

String _orientationLabel(String code) {
  const Map<String, String> labels = <String, String>{
    'straight': 'Hetero',
    'gay': 'Gay',
    'lesbian': 'Lesbiana',
    'bisexual': 'Bisexual',
    'pansexual': 'Pansexual',
    'asexual': 'Asexual',
    'demisexual': 'Demisexual',
    'queer': 'Queer',
    'questioning': 'Cuestionándose',
    'other': 'Otra',
  };
  return labels[code] ?? code;
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 15))),
        ],
      ),
    );
  }
}

class _PhotoFallback extends StatelessWidget {
  const _PhotoFallback({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final String initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    return ColoredBox(
      color: context.colors.surfaceHigh,
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            color: context.colors.textMuted,
            fontSize: 96,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

/// Estado de fin de feed con acción principal (p. ej. "Segunda vuelta") y una
/// secundaria (p. ej. "Recargar"). Similar a AttraEmptyState pero con 2 botones.
class _FeedEndState extends StatelessWidget {
  const _FeedEndState({
    required this.icon,
    required this.title,
    required this.message,
    required this.primaryLabel,
    required this.onPrimary,
    required this.secondaryLabel,
    required this.onSecondary,
  });

  final IconData icon;
  final String title;
  final String message;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final String secondaryLabel;
  final VoidCallback onSecondary;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const MercuryArrival(
              child: MercuryImage(MercuryPiece.atraccion, size: 176),
            ),
            const SizedBox(height: 18),
            Text(title,
                style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(message,
                textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: onPrimary,
              icon: Icon(icon, size: 20),
              label: Text(primaryLabel),
            ),
            const SizedBox(height: 4),
            TextButton(onPressed: onSecondary, child: Text(secondaryLabel)),
          ],
        ),
      ),
    );
  }
}
