import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'src/widgets/attra_violet.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'l10n/app_localizations.dart';
import 'src/features/ads/data/ads_service.dart';
import 'src/features/auth/data/auth_service.dart';
import 'src/features/auth/data/user_repository.dart';
import 'src/features/auth/presentation/session_controller.dart';
import 'src/features/auth/presentation/session_gate.dart';
import 'src/features/ai_visual/data/ai_visual_service.dart';
import 'src/features/chat/data/chat_repository.dart';
import 'src/features/chat/data/chat_service.dart';
import 'src/features/chat/data/reply_suggestion_service.dart';
import 'src/features/date_plans/data/date_plan_repository.dart';
import 'src/features/date_plans/data/date_plan_service.dart';
import 'src/features/safedate/data/safedate_service.dart';
import 'src/features/social/data/friend_group_service.dart';
import 'src/features/social/data/friend_mode_service.dart';
import 'src/features/social/data/social_discovery_service.dart';
import 'src/features/feed/data/feed_metrics_service.dart';
import 'src/features/notifications/data/notification_service.dart';
import 'src/features/notifications/data/push_service.dart';
import 'src/features/integrations/data/spotify_auth_service.dart';
import 'src/features/integrations/domain/integration_connector.dart';
import 'src/features/match/data/match_repository.dart';
import 'src/features/match/data/match_service.dart';
import 'src/features/monetization/data/boost_service.dart';
import 'src/features/monetization/data/entitlement_service.dart';
import 'src/features/monetization/data/feature_flag_service.dart';
import 'src/features/onboarding/data/onboarding_repository.dart';
import 'src/features/onboarding/data/voice_profile_service.dart';
import 'src/features/feed/data/ranking_signals_repository.dart';
import 'src/features/profile/data/profile_summary_repository.dart';
import 'src/features/settings/data/settings_repository.dart';
import 'src/features/spark/data/spark_analytics.dart';
import 'src/features/spark/data/spark_repository.dart';
import 'src/features/spark/data/spark_service.dart';
import 'src/features/security/presentation/lock_screen.dart';
import 'src/security/app_lock_controller.dart';
import 'src/theme/app_theme.dart';
import 'src/theme/theme_controller.dart';
import 'src/features/stories/data/story_repository.dart';
import 'src/features/stories/data/story_service.dart';

class AttraApp extends StatefulWidget {
  const AttraApp({super.key});

  @override
  State<AttraApp> createState() => _AttraAppState();
}

class _AttraAppState extends State<AttraApp> with WidgetsBindingObserver {
  late final SessionController _sessionController;
  static const String _firestoreDatabaseId = String.fromEnvironment(
    'FIREBASE_FIRESTORE_DATABASE_ID',
    defaultValue: 'attra-database',
  );
  static const String _voiceStorageBucket = String.fromEnvironment(
    'VOICE_PROFILE_STORAGE_BUCKET',
  );

  @override
  void initState() {
    super.initState();
    // Bloqueo de app: lee el estado (PIN/biometría) del almacenamiento seguro.
    // Si está activo, la app arranca bloqueada. Observa el ciclo de vida para
    // re-bloquear al pasar a segundo plano.
    WidgetsBinding.instance.addObserver(this);
    AppLockController.instance.load();
    if (kDebugMode) {
      debugPrint(
        '[Attra] Firebase projectId=${Firebase.app().options.projectId} databaseId=$_firestoreDatabaseId',
      );
    }
    if (kDebugMode) {
      FirebaseAuth.instance
          .setSettings(appVerificationDisabledForTesting: true);
    }

    final FirebaseFirestore firestore = FirebaseFirestore.instanceFor(
      app: Firebase.app(),
      databaseId: _firestoreDatabaseId,
    );
    // CACHÉ OFFLINE: persiste en disco y sin límite de tamaño. Hace que la app
    // arranque mostrando datos al instante (last-known) y luego refresque desde
    // el servidor en segundo plano. `instanceFor` devuelve siempre el mismo
    // singleton para (app, databaseId), así que basta configurarlo una vez aquí
    // antes de la primera consulta. Best-effort: si ya se usó, ignora el error.
    try {
      firestore.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );
    } catch (_) {/* settings ya aplicados o no soportados */}
    // Las Cloud Functions estan desplegadas en europe-west1 (ver functions/).
    final FirebaseFunctions functions =
        FirebaseFunctions.instanceFor(region: 'europe-west1');
    // El audio de onboarding puede vivir en un bucket efímero europeo
    // independiente del almacenamiento histórico de la app.
    final FirebaseStorage voiceStorage = _voiceStorageBucket.isEmpty
        ? FirebaseStorage.instance
        : FirebaseStorage.instanceFor(
            app: Firebase.app(),
            bucket: _voiceStorageBucket,
          );

    final PushService pushService = PushService(functions: functions);
    _sessionController = SessionController(
      authService: AuthService(
        beforeLogout: pushService.unregister,
        firebaseAuth: FirebaseAuth.instance,
        googleSignIn: GoogleSignIn(scopes: const <String>['email']),
      ),
      userRepository: UserRepository(
        firestore: FirebaseFirestore.instanceFor(
          app: Firebase.app(),
          databaseId: _firestoreDatabaseId,
        ),
        storage: FirebaseStorage.instance,
      ),
      onboardingRepository: OnboardingRepository(
        firestore: FirebaseFirestore.instanceFor(
          app: Firebase.app(),
          databaseId: _firestoreDatabaseId,
        ),
        storage: FirebaseStorage.instance,
      ),
      voiceProfileService: VoiceProfileService(
        storage: voiceStorage,
        functions: functions,
      ),
      settingsRepository: SettingsRepository(
        firestore: FirebaseFirestore.instanceFor(
          app: Firebase.app(),
          databaseId: _firestoreDatabaseId,
        ),
      ),
      entitlementService: FirestoreEntitlementService(
        firestore: FirebaseFirestore.instanceFor(
          app: Firebase.app(),
          databaseId: _firestoreDatabaseId,
        ),
      ),
      featureFlagService: FirestoreFeatureFlagService(
        firestore: FirebaseFirestore.instanceFor(
          app: Firebase.app(),
          databaseId: _firestoreDatabaseId,
        ),
      ),
      matchService: MatchService(
        repository: MatchRepository(firestore: firestore),
        functions: functions,
      ),
      chatService: ChatService(
        repository: ChatRepository(firestore: firestore),
        functions: functions,
        storage: FirebaseStorage.instance,
      ),
      datePlanService: DatePlanService(
        repository: DatePlanRepository(firestore: firestore),
        functions: functions,
      ),
      safeDateService: SafeDateService(
        firestore: firestore,
        functions: functions,
      ),
      friendModeService: FriendModeService(firestore: firestore),
      friendGroupService: FriendGroupService(
        firestore: firestore,
        functions: functions,
        storage: FirebaseStorage.instance,
      ),
      socialDiscoveryService: SocialDiscoveryService(firestore: firestore),
      profileSummaryRepository: ProfileSummaryRepository(firestore: firestore),
      rankingSignalsRepository: RankingSignalsRepository(firestore: firestore),
      integrationConnector:
          CompositeIntegrationConnector(<IntegrationConnector>[
        SpotifyAuthService(functions: functions),
      ]),
      storyService: StoryService(
        repository: StoryRepository(firestore: firestore),
        functions: functions,
        storage: FirebaseStorage.instance,
      ),
      aiVisualService: AiVisualService(
        functions: functions,
        storage: FirebaseStorage.instance,
      ),
      replySuggestionService: ReplySuggestionService(functions: functions),
      sparkService: SparkService(
        repository: SparkRepository(firestore: firestore),
        analytics: SparkAnalytics(firestore: firestore),
        functions: functions,
      ),
      boostService: BoostService(
        firestore: firestore,
        functions: functions,
      ),
      feedMetricsService: FeedMetricsService(firestore: firestore),
      notificationService: NotificationService(firestore: firestore),
    );

    // AdMob: inicializa el SDK (no-op en web/desktop). Best-effort.
    AdsService.instance.init();

    // Push (FCM): registra el token al iniciar sesión, lo retira al cerrarla.
    // Best-effort (móvil); no-op en web/desktop. La bandeja in-app funciona
    // igual sin push.
    FirebaseAuth.instance.authStateChanges().listen((User? user) {
      if (user != null) {
        pushService.init(user.uid);
      } else {
        pushService.unregister();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-bloquea al salir de primer plano: al volver, se pide PIN/biometría.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      AppLockController.instance.lock();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sessionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Repinta al instante cuando cambia el modo (toggle de Ajustes) o al cargar
    // la preferencia del usuario en la sesión.
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance,
      builder: (BuildContext context, ThemeMode mode, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Attra',
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          // i18n: la app sigue el idioma del SISTEMA. Si el dispositivo está en
          // un idioma soportado (es/en) se usa ese; si no, cae a español.
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          // Gate de bloqueo: sobre TODA la app (incluido login). Cuando el PIN
          // está activo y la app bloqueada, tapa el contenido con LockScreen.
          builder: (BuildContext context, Widget? child) {
            // Estilo de la barra de estado por defecto (pantallas SIN AppBar,
            // p. ej. el feed): iconos oscuros en tema claro, claros en oscuro.
            final bool isLight =
                Theme.of(context).brightness == Brightness.light;
            final SystemUiOverlayStyle overlay = (isLight
                    ? SystemUiOverlayStyle.dark
                    : SystemUiOverlayStyle.light)
                .copyWith(statusBarColor: Colors.transparent);
            return violetViewport(
                context,
                AnnotatedRegion<SystemUiOverlayStyle>(
                  value: overlay,
                  child: AnimatedBuilder(
                    animation: AppLockController.instance,
                    builder: (BuildContext context, _) {
                      final AppLockController lock = AppLockController.instance;
                      // Hasta saber si hay bloqueo, tapa el contenido (evita que se
                      // vea algo antes de pedir el PIN al arrancar).
                      final bool cover = !lock.isLoaded || lock.isLocked;
                      return Stack(
                        children: <Widget>[
                          if (child != null) child,
                          if (cover && lock.isLoaded)
                            LockScreen(controller: lock)
                          else if (cover)
                            const ColoredBox(color: Color(0xFF0E0E10)),
                        ],
                      );
                    },
                  ),
                ));
          },
          home: SessionGate(controller: _sessionController),
        );
      },
    );
  }
}
