import 'src/features/calls/local_calls.dart';
import 'dart:async';
import 'package:attra/src/widgets/portrait_asset.dart';
import 'package:attra/src/widgets/attra_violet.dart';
import 'package:attra/src/widgets/attra_image.dart';

import 'package:attra/l10n/app_localizations.dart';
import 'package:attra/src/features/ai_visual/data/ai_visual_service.dart';
import 'package:attra/src/features/auth/domain/app_user.dart';
import 'package:attra/src/features/chat/data/chat_service.dart';
import 'package:attra/src/features/chat/data/reply_suggestion_service.dart';
import 'package:attra/src/features/chat/domain/chat.dart';
import 'package:attra/src/features/feed/data/ranking_signals_repository.dart';
import 'package:attra/src/features/feed/domain/feed_exclusions.dart';
import 'package:attra/src/features/home/presentation/home_shell.dart';
import 'package:attra/src/features/match/data/match_service.dart';
import 'package:attra/src/features/match/domain/like.dart';
import 'package:attra/src/features/match/domain/user_match.dart';
import 'package:attra/src/features/monetization/data/entitlement_service.dart';
import 'package:attra/src/features/monetization/data/feature_flag_service.dart';
import 'package:attra/src/features/monetization/domain/monetization_feature_flags.dart';
import 'package:attra/src/features/monetization/domain/user_entitlements.dart';
import 'package:attra/src/features/profile/data/profile_summary_repository.dart';
import 'package:attra/src/features/profile/domain/profile_prompt.dart';
import 'package:attra/src/features/profile/domain/profile_state.dart';
import 'package:attra/src/features/profile/domain/profile_summary.dart';
import 'package:attra/src/features/profile/domain/profile_trait.dart';
import 'package:attra/src/features/settings/data/settings_repository.dart';
import 'package:attra/src/features/social/domain/intent_mode.dart';
import 'package:attra/src/features/stories/data/story_service.dart';
import 'package:attra/src/features/stories/domain/story.dart';
import 'package:attra/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:attra/src/features/chat/domain/chat_message.dart';
import 'package:attra/src/features/feed/domain/ranking.dart';
import 'package:attra/src/features/match/domain/match_flow_result.dart';
import 'package:attra/src/features/monetization/domain/subscription_tier.dart';
import 'package:attra/src/widgets/attra_mercury.dart';
import 'package:attra/src/features/profile/domain/profile_traits_catalog.dart';
import 'main.dart' as app;

// Entrada de QA en Web. main.dart, el punto de entrada de distribución,
// no importa los datos ni los adaptadores de esta sesión local.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Uri.base.queryParameters['modo'] != 'local') return app.main();
  await Mercury.load();
  AttraImage.localProvider = PortraitAsset.new;
  runApp(localSession(allProfiles: Uri.base.queryParameters['todos'] == '1'));
}

Widget localSession({bool allProfiles = false}) {
  final store = _Data(allProfiles);
  final calls = LocalCalls(seed: !allProfiles);
  final settings = _Settings();
  final matches = _MatchService(store);
  final chats = _ChatService(store);
  final profile = <String, dynamic>{
    'profile': <String, dynamic>{
      'gender': 'male',
      'displayName': 'Mateo',
      'city': 'Madrid',
      'bio':
          'Si el plan tiene terraza, me apunto. Hago fotos de los sitios a los que quiero volver.',
      'photoUrl': _photo(9),
      'jobTitle': 'Diseñador',
      'interests': ['Café', 'Fotografía']
    },
    'appearance': <String, dynamic>{'heightCm': 181},
    'preferences': <String, dynamic>{
      'interestedIn': ['female']
    },
  };
  var prompts = <ProfilePrompt>[];
  var intent = IntentMode.dating;
  var interests = ['female'];
  bool slow = false;
  AppUser readUser() => AppUser(
      uid: 'me',
      email: 'mateo@attra.test',
      displayName: 'Mateo',
      photoUrl: _photo(9),
      onboardingCompleted: true,
      profileCompleted: true,
      profileCompletionPercent: 80,
      isBot: false,
      age: 30,
      identityApproved: true,
      tutorialCompleted: true,
      analyticsConsent: false,
      gender: 'male',
      intentMode: intent,
      interestedIn: interests,
      countryName: 'España',
      countryIso2: 'ES',
      city: 'Madrid',
      slowDatingEnabled: slow,
      useLocationForMatching: false,
      placeLatitude: 40.4168,
      placeLongitude: -3.7038,
      interests: const ['Café', 'Fotografía'],
      subscriptionTier: SubscriptionTier.plus,
      hasActiveSubscription: true);
  final current = ValueNotifier<AppUser>(readUser());
  return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark.copyWith(platform: TargetPlatform.iOS),
      locale: const Locale('es'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => violetViewport(context, child!),
      home: ValueListenableBuilder<AppUser>(
          valueListenable: current,
          builder: (context, user, _) => HomeShell(
                user: user,
                callService: calls,
                onLogout: () => runApp(localSession(allProfiles: allProfiles)),
                onLoadProfileState: () async => const ProfileCompletionState(
                    percent: 80,
                    pendingTasks: ['Añade una nota de voz'],
                    availableRewards: [],
                    claimedRewards: [],
                    additionalPhotos: [],
                    prompts: [],
                    locationPermissionStatus: 'denied',
                    locationGranted: false),
                onLoadSeedProfiles: () async => _people,
                onLoadProfileRaw: () async => profile,
                onSetTrait: (ProfileTraitDefinition def, Object? value) async {
                  (profile.putIfAbsent(def.group, () => <String, dynamic>{})
                      as Map)[def.field] = value;
                  if (def.key == 'interestedIn' && value is List) {
                    interests = List<String>.from(value);
                  }
                  current.value = readUser();
                },
                onLoadProfilePrompts: () async => List.of(prompts),
                onSaveProfilePrompts: (p) async {
                  prompts = List.of(p);
                },
                onSetTraitVisibility: (key,
                    {required visibleInProfile,
                    required useForMatching,
                    required useForFilters}) async {
                  (profile.putIfAbsent(
                          'traitVisibility', () => <String, dynamic>{})
                      as Map)[key] = {
                    'visibleInProfile': visibleInProfile,
                    'useForMatching': useForMatching,
                    'useForFilters': useForFilters
                  };
                },
                onSetIntentMode: (m) async {
                  intent = m;
                  current.value = readUser();
                },
                onSetSlowDating: (value) async {
                  slow = value;
                  current.value = readUser();
                },
                onLoadProfileByUid: (id) async =>
                    _people.where((p) => p.id == id).firstOrNull,
                settingsRepository: settings,
                entitlementService: _Entitlements(),
                featureFlagService: _Flags(),
                matchService: matches,
                chatService: chats,
                profileSummaryRepository: _Summaries(),
                rankingSignalsRepository: _Ranking(),
                storyService: _StoryService(),
                aiVisualService: _AiVisual(),
                replySuggestionService: _Replies(),
                onLoadIntroMedia: () async => (audio: null, video: null),
                onUploadAdditionalPhoto: (
                        {required Uint8List photoBytes,
                        required String fileExtension,
                        required String source}) async =>
                    _disabled(),
                onDeleteAdditionalPhoto: (id) async => _disabled(),
                onAddPrompt: (text) async => _disabled(),
                onClaimReward: (r) async => _disabled(),
                onDeleteAccount: () async => _disabled(),
                onUploadIntroAudio: (
                        {required bytes,
                        required contentType,
                        required extension,
                        required durationMs}) async =>
                    _disabled(),
                onDeleteIntroAudio: () async => _disabled(),
                onUploadIntroVideo: (
                        {required bytes,
                        required contentType,
                        required extension,
                        required durationMs}) async =>
                    _disabled(),
                onDeleteIntroVideo: () async => _disabled(),
                onSetAiConsent: (v) async => _disabled(),
                onSetChatSuggestionsConsent: (v) async => _disabled(),
                onSetThemeMode: (v) async => _disabled(),
                onRepublishDiscovery: () async {},
                onSetTravelLocation: (
                        {required active,
                        iso2 = '',
                        city = '',
                        country = ''}) async =>
                    _disabled(),
              )));
}

Never _disabled() =>
    throw UnsupportedError('Esta función necesita iniciar sesión en Attra.');

String _photo(int i) => kIsWeb
    ? 'asset:local/p$i.jpg'
    : Uri.base.resolve('local/p$i.jpg').toString();
// Personas ficticias. Solo se incluyen en el punto de entrada web de pruebas.
const _characters = [
  (
    name: 'Inés',
    age: 28,
    job: 'Arquitecta',
    cm: 168,
    bio: 'Un buen plan empieza con café.',
    tags: <String>['Café', 'Vinilos', 'Fotografía'],
    sunday: 'Café sin prisa, perderme por el Rastro y volver con un vinilo.',
    question: 'El último disco que me llevé',
    answer: 'Lo elegí solo por la portada. Ahora lo pongo cada vez que cocino.',
    gallery: <int>[0, 10, 12],
    traits: <String, String>{
      'eyes': 'brown',
      'hair': 'brown',
      'relationshipGoal': 'serious_relationship',
      'smoking': 'never',
      'drinking': 'socially'
    }
  ),
  (
    name: 'Vera',
    age: 27,
    job: 'Fotógrafa',
    cm: 172,
    bio: 'Me quedan dos fotos en el carrete. ¿Dónde vamos?',
    tags: <String>['Fotografía', 'Cine', 'Viajes'],
    sunday:
        'Revelar las fotos del último viaje y elegir juntos la siguiente estación.',
    question: 'Un detalle que me gana',
    answer: 'Que te acuerdes de en qué lado del tren da el sol.',
    gallery: <int>[1, 11, 13],
    traits: <String, String>{
      'eyes': 'blue',
      'hair': 'blonde',
      'relationshipGoal': 'open_to_see',
      'smoking': 'never',
      'drinking': 'never'
    }
  ),
  (
    name: 'Alba',
    age: 30,
    job: 'Ilustradora',
    cm: 166,
    bio: 'Hago retratos en las servilletas de los bares.',
    tags: <String>['Ilustración', 'Baile', 'Conciertos'],
    sunday:
        'Comprar flores en Tirso de Molina y bailar salsa hasta que anochezca.',
    question: 'Una apuesta',
    answer: 'Te dibujo en treinta segundos si tú pides por los dos.',
    gallery: <int>[2, 14],
    traits: <String, String>{
      'eyes': 'brown',
      'hair': 'black',
      'relationshipGoal': 'meet_people',
      'smoking': 'never',
      'drinking': 'socially'
    }
  ),
  (
    name: 'Lucía',
    age: 26,
    job: 'Pastelera',
    cm: 162,
    bio: 'Busco cómplice para catar todas las palmeras de Madrid.',
    tags: <String>['Repostería', 'Picnic', 'Café'],
    sunday:
        'Pan crujiente, uvas y una manta en el Retiro. La siesta viene incluida.',
    question: 'Mi pequeño secreto',
    answer: 'Mi abuela sigue pensando que hago yo la masa de hojaldre.',
    gallery: <int>[3, 15],
    traits: <String, String>{
      'eyes': 'hazel',
      'hair': 'brown',
      'relationshipGoal': 'serious_relationship',
      'smoking': 'never',
      'drinking': 'never'
    }
  ),
  (
    name: 'Julia',
    age: 32,
    job: 'Bióloga marina',
    cm: 174,
    bio: 'Nado en el Cantábrico hasta en febrero.',
    tags: <String>['Natación', 'Viajes', 'Esquí'],
    sunday: 'Salir al agua cuando aún no hay nadie y volver a por churros.',
    question: 'Dos verdades y una mentira',
    answer: 'He buceado de noche, sé tocar el oboe y me mareo en barco.',
    gallery: <int>[4, 16],
    traits: <String, String>{
      'eyes': 'brown',
      'hair': 'black',
      'relationshipGoal': 'serious_relationship',
      'smoking': 'never',
      'drinking': 'socially'
    }
  ),
  (
    name: 'Marta',
    age: 28,
    job: 'Montadora de cine',
    cm: 165,
    bio: 'Tengo una lista de cines con butacas que no crujen.',
    tags: <String>['Cine', 'Teatro', 'Viajes'],
    sunday:
        'Sesión de las doce en la Filmoteca y discutir el final mientras comemos.',
    question: 'Mi próxima escapada',
    answer:
        'Volver a Lisboa. Me falta encontrar una tienda de carteles que vi desde el tranvía.',
    gallery: <int>[5, 17],
    traits: <String, String>{
      'eyes': 'brown',
      'hair': 'brown',
      'relationshipGoal': 'open_to_see',
      'smoking': 'occasionally',
      'drinking': 'socially'
    }
  ),
  (
    name: 'Sara',
    age: 30,
    job: 'Librera',
    cm: 170,
    bio: 'Me sé de memoria la ruta de pintxos de la Parte Vieja.',
    tags: <String>['Lectura', 'Gastronomía', 'Surf'],
    sunday: 'Leer en la playa con un jersey enorme y el móvil en casa.',
    question: 'Te recomendaré un libro',
    answer: 'Dime la última película que te hizo llorar y me la juego.',
    gallery: <int>[6, 18],
    traits: <String, String>{
      'eyes': 'green',
      'hair': 'red',
      'relationshipGoal': 'serious_relationship',
      'smoking': 'never',
      'drinking': 'socially'
    }
  ),
  (
    name: 'Lara',
    age: 29,
    job: 'Fisioterapeuta',
    cm: 171,
    bio: 'Subo por las vistas. Bajo por la tortilla.',
    tags: <String>['Senderismo', 'Escalada', 'Café'],
    sunday: 'La Pedriza a primera hora, café de termo y una tarde de sofá.',
    question: 'Mi talento menos útil',
    answer: 'Reconozco casi cualquier ruta de la sierra por la primera curva.',
    gallery: <int>[7, 19],
    traits: <String, String>{
      'eyes': 'hazel',
      'hair': 'brown',
      'relationshipGoal': 'open_to_see',
      'smoking': 'never',
      'drinking': 'never'
    }
  ),
  (
    name: 'Nora',
    age: 27,
    job: 'Ceramista',
    cm: 164,
    bio: 'Mis tazas tienen asa para zurdos.',
    tags: <String>['Cerámica', 'Conciertos', 'Diseño'],
    sunday:
        'Abrir el horno del taller, estrenar una taza y salir a escuchar música en directo.',
    question: 'Una primera cita diferente',
    answer: 'Te enseño a usar el torno y tú eliges el concierto de después.',
    gallery: <int>[8, 20],
    traits: <String, String>{
      'eyes': 'brown',
      'hair': 'black',
      'relationshipGoal': 'meet_people',
      'smoking': 'never',
      'drinking': 'socially'
    }
  ),
];

final _people = List.generate(_characters.length, (i) {
  final c = _characters[i];
  return SeedProfile(
      id: 'p$i',
      displayName: c.name,
      age: c.age,
      city: 'Madrid',
      country: 'España',
      countryIso2: 'ES',
      gender: 'female',
      interestedIn: const ['male'],
      orientation: const [],
      bio: c.bio,
      jobTitle: c.job,
      company: '',
      interests: c.tags,
      photoUrl: _photo(i),
      isBot: false,
      botProfileVersion: 1,
      botScenario: '',
      seedQualityScore: 100 - i,
      heightCm: c.cm,
      verified: i.isEven,
      relationshipGoal: c.traits['relationshipGoal']!,
      smoking: c.traits['smoking']!,
      drinking: c.traits['drinking']!,
      lat: 40.4168 + [3, 2, 5, 4, 7, 6, 9, 8, 1][i] / 111,
      lng: -3.7038,
      photos: [
        for (final (order, id) in c.gallery.indexed)
          AdditionalPhoto(
              url: _photo(id), storagePath: '', source: 'local', order: order)
      ],
      profilePrompts: [
        PublicPrompt(
            id: 'domingo', question: 'Mi domingo ideal', answer: c.sunday),
        PublicPrompt(id: 'historia', question: c.question, answer: c.answer),
      ]);
});
mixin _Unexpected {
  @override
  dynamic noSuchMethod(Invocation invocation) => _disabled();
}

class _Settings with _Unexpected implements SettingsRepository {
  final values = <String, dynamic>{};
  @override
  Future<Map<String, dynamic>> loadSettings(String uid) async => Map.of(values);
  @override
  Future<void> patchValues(String uid, Map<String, Object?> fields) async {
    values.addAll(fields);
  }
}

class _Entitlements with _Unexpected implements EntitlementService {
  @override
  Stream<UserEntitlements> watchEntitlements(String uid) =>
      getEntitlements(uid).asStream();
  @override
  Future<UserEntitlements> getEntitlements(String uid) async =>
      UserEntitlements.forTier(
          uid: uid, tier: SubscriptionTier.plus, isLifetime: true);
}

class _Flags with _Unexpected implements FeatureFlagService {
  @override
  Stream<MonetizationFeatureFlags> watchFlags() => fetchFlags().asStream();
  @override
  Future<MonetizationFeatureFlags> fetchFlags() async =>
      const MonetizationFeatureFlags(
          visualSearchEnabled: false, aiProcessingEnabled: false);
}

class _Ranking with _Unexpected implements RankingSignalsRepository {
  @override
  Future<void> prefetch(Iterable<String> uids) async {}
  @override
  RankingSignals signalsFor(String uid) => const RankingSignals();
  @override
  RankingSignals? peek(String uid) => null;
}

class _Summaries with _Unexpected implements ProfileSummaryRepository {
  @override
  Future<ProfileSummary> fetch(String uid) async =>
      peek(uid) ?? ProfileSummary.unknown;
  @override
  ProfileSummary? peek(String uid) {
    final p = _people.where((p) => p.id == uid).firstOrNull;
    if (p == null) return null;
    return ProfileSummary(
        uid: uid,
        displayName: p.displayName,
        photoUrl: p.photoUrl,
        verified: p.verified,
        age: p.age,
        interests: p.interests,
        city: p.city,
        headline: p.jobTitle);
  }
}

class _AiVisual with _Unexpected implements AiVisualService {}

class _Replies with _Unexpected implements ReplySuggestionService {}

class _StoryService implements StoryService {
  @override
  Stream<Map<String, List<Story>>> observeLiveStoriesForMatches({
    String excludeUid = '',
    Set<String> excludedOwners = const <String>{},
  }) =>
      const Stream<Map<String, List<Story>>>.empty();

  @override
  Future<bool> storiesEnabled() async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('No se esperaba ${invocation.memberName}');
}

class _Data {
  final changes = StreamController<void>.broadcast();
  final received = {'p0', 'p1', 'p2'};
  final liked = {'p8'};
  final passed = <String>{};
  final blocked = <String>{};
  final paired = {'p4', 'p5', 'p6', 'p7'};
  final threads = <String, List<ChatMessage>>{};
  final unread = {'p5', 'p6'};
  final start = DateTime.now();
  _Data(bool allProfiles) {
    if (allProfiles) {
      liked.clear();
      paired.clear();
      unread.clear();
      return;
    }
  }
  Stream<T> watch<T>(T Function() read) async* {
    yield read();
    yield* changes.stream.map((_) => read());
  }

  void notify() => changes.add(null);
  String add(String who, String text, {required bool mine}) {
    final list = threads.putIfAbsent(who, () => []);
    final id = '$who-${list.length}';
    list.add(ChatMessage(
        id: id,
        senderId: mine ? 'me' : who,
        receiverId: mine ? who : 'me',
        type: MessageType.text,
        text: text,
        status: MessageStatus.sent,
        createdAt: DateTime.now()));
    return id;
  }

  UserMatch match(String who) => UserMatch(
      id: 'me_$who',
      users: ['me', who],
      userA: 'me',
      userB: who,
      status: MatchStatus.active,
      createdBy: who,
      createdByAction: LikeType.like,
      hasAttra: false,
      chatId: 'me_$who',
      createdAt: start,
      lastMessageAt: threads[who]?.lastOrNull?.createdAt);
  Chat chat(String who) {
    final m = threads[who]?.lastOrNull;
    return Chat(
        id: 'me_$who',
        matchId: 'me_$who',
        users: ['me', who],
        status: ChatStatus.active,
        unreadCountByUser: {'me': unread.contains(who) ? 1 : 0},
        typingByUser: const {},
        createdAt: start,
        lastMessage: m?.text,
        lastMessageAt: m?.createdAt,
        lastMessageSenderId: m?.senderId,
        lastMessageType: m?.type,
        updatedAt: m?.createdAt ?? start);
  }

  List<Like> likes(bool sent) => [
        for (final id in sent ? liked : received)
          Like(
              fromUid: sent ? 'me' : id,
              toUid: sent ? id : 'me',
              type: LikeType.like,
              status: LikeStatus.active,
              createdAt: start)
      ];
}

class _MatchService with _Unexpected implements MatchService {
  _MatchService(this.db);

  @override
  Future<Map<String, int>> filterCandidates(List<String> ids,
      Map<String, String> preferences, Set<String> mandatory) async {
    final result = <String, int>{};
    for (final id in ids) {
      final i = int.parse(id.substring(1));
      int score = 0;
      bool include = true;
      for (final entry in preferences.entries) {
        final trait = ProfileTraitsCatalog.byKey(entry.key);
        // Valores de prueba deterministas. No se infiere nada de las fotos.
        final opts = trait?.options;
        final hit = trait?.sensitive == false &&
            opts != null &&
            opts.isNotEmpty &&
            opts.any((option) => option.value == entry.value) &&
            (_characters[i].traits[entry.key] ?? opts[i % opts.length].value) ==
                entry.value;
        if (mandatory.contains(entry.key)) {
          if (!hit) include = false;
        } else if (hit) {
          score++;
        }
      }
      if (include) result[id] = score;
    }
    return result;
  }

  final _Data db;
  @override
  Stream<List<Like>> observeReceivedLikes(String uid) =>
      db.watch(() => db.likes(false));
  @override
  Stream<List<Like>> observeSentLikes(String uid) =>
      db.watch(() => db.likes(true));
  @override
  Stream<List<UserMatch>> observeMatches(String uid) =>
      db.watch(() => db.paired.map(db.match).toList());
  @override
  Stream<UserMatch?> observeMatchById(String matchId) =>
      db.watch(() => db.paired.contains(matchId.substring(3))
          ? db.match(matchId.substring(3))
          : null);
  @override
  Future<FeedExclusions> fetchExcludedUids(String uid) async => FeedExclusions(
      liked: {...db.liked},
      passed: {...db.passed},
      matched: {...db.paired},
      blocked: {...db.blocked});
  @override
  Future<void> passProfile(String toUid) async {
    db.passed.add(toUid);
    db.received.remove(toUid);
    db.notify();
  }

  @override
  Future<bool> rewindFeedAction(
      {required String targetUid, required String action}) async {
    if (db.paired.contains(targetUid)) return false;
    db.passed.remove(targetUid);
    db.liked.remove(targetUid);
    db.notify();
    return true;
  }

  @override
  Future<String> reportUser(
          {required String reportedUid,
          required String reason,
          String details = '',
          String? matchId,
          String? chatId,
          String? messageId,
          String? storyId}) async =>
      'local-report';
  @override
  Future<void> unmatch(String matchId) async {
    final who = matchId.substring(3);
    db.paired.remove(who);
    db.passed.add(who);
    db.notify();
  }

  @override
  Future<void> blockUser(String blockedUid) async {
    db.blocked.add(blockedUid);
    db.liked.remove(blockedUid);
    db.received.remove(blockedUid);
    db.paired.remove(blockedUid);
    db.notify();
  }

  bool _superUsed = false;
  @override
  Future<MatchFlowResult> sendAttra(String toUid,
      {String? targetPhotoId,
      String? comment,
      String? promptId,
      String? promptQuestion,
      String? promptAnswer}) async {
    if (_superUsed) {
      return const MatchFlowResult(outcome: MatchOutcome.insufficientAttras);
    }
    _superUsed = true;
    return sendLike(toUid);
  }

  @override
  Future<MatchFlowResult> sendLike(String toUid,
      {String? targetPhotoId,
      String? comment,
      String? promptId,
      String? promptQuestion,
      String? promptAnswer}) async {
    if (db.received.remove(toUid)) {
      db.paired.add(toUid);
      db.notify();
      return MatchFlowResult(
          outcome: MatchOutcome.matched,
          matchId: 'me_$toUid',
          chatId: 'me_$toUid');
    }
    db.liked.add(toUid);
    db.notify();
    return const MatchFlowResult.liked();
  }
}

class _ChatService with _Unexpected implements ChatService {
  _ChatService(this.db);
  final _Data db;
  @override
  Stream<List<Chat>> observeChats(String uid) =>
      db.watch(() => db.paired.map(db.chat).toList());
  @override
  Stream<Chat?> observeChatById(String chatId) =>
      db.watch(() => db.paired.contains(chatId.substring(3))
          ? db.chat(chatId.substring(3))
          : null);
  @override
  Stream<List<ChatMessage>> observeMessages(String chatId) => db
      .watch(() => List<ChatMessage>.of(db.threads[chatId.substring(3)] ?? []));
  @override
  Future<void> markAsRead(String chatId) async {
    if (db.unread.remove(chatId.substring(3))) db.notify();
  }

  @override
  Future<void> markAsUnread(String chatId) async {
    if (db.unread.add(chatId.substring(3))) db.notify();
  }

  @override
  Future<void> setTyping(String chatId, bool isTyping) async {}
  @override
  Future<String> sendMessage(
      {required String chatId,
      required String text,
      String? gameSessionId}) async {
    final id = db.add(chatId.substring(3), text, mine: true);
    db.notify();
    return id;
  }
}
