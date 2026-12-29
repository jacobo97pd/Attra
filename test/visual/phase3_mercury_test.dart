import 'dart:io';
import 'dart:ui' as ui;

import 'package:attra/src/features/auth/domain/app_user.dart';
import 'package:attra/src/features/chat/data/chat_service.dart';
import 'package:attra/src/features/chat/domain/chat.dart';
import 'package:attra/src/features/chat/domain/chat_message.dart';
import 'package:attra/src/features/chat/presentation/chat_detail_screen.dart';
import 'package:attra/src/features/chat/presentation/chats_screen.dart';
import 'package:attra/src/features/feed/presentation/feed_screen.dart';
import 'package:attra/src/features/home/presentation/home_screen.dart';
import 'package:attra/src/features/match/data/match_service.dart';
import 'package:attra/src/features/match/domain/like.dart';
import 'package:attra/src/features/match/domain/user_match.dart';
import 'package:attra/src/features/match/presentation/likes_received_screen.dart';
import 'package:attra/src/features/profile/data/profile_summary_repository.dart';
import 'package:attra/src/features/profile/domain/profile_prompt.dart';
import 'package:attra/src/features/profile/domain/profile_state.dart';
import 'package:attra/src/features/profile/domain/profile_summary.dart';
import 'package:attra/src/features/profile/domain/profile_trait.dart';
import 'package:attra/src/theme/app_theme.dart';
import 'package:attra/src/widgets/attra_destination_bar.dart';
import 'package:attra/src/widgets/attra_mercury.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pantallas con sesión y datos locales, en los dos temas, a tamaño normal y en
/// el peor caso (320 px con texto al 200 %). Con `ATTRA_REVIEW_OUTPUT` guarda
/// las capturas.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await Mercury.load();
    for (final (String family, Future<ByteData> data)
        in <(String, Future<ByteData>)>[
      ('Manrope', rootBundle.load('assets/fonts/manrope/Manrope-Variable.ttf')),
      (
        'Roboto',
        File('test/visual/fonts/Roboto-Variable.ttf')
            .readAsBytes()
            .then((Uint8List b) => ByteData.sublistView(b))
      ),
      ('MaterialIcons', rootBundle.load('fonts/MaterialIcons-Regular.otf')),
    ]) {
      await (FontLoader(family)..addFont(data)).load();
    }
  });
  const MethodChannel record = MethodChannel('com.llfbandit.record/messages');
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(record, (_) async => null));
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(record, null));

  final Map<String, Widget Function()> screens = <String, Widget Function()>{
    'feed': () => _shell(0, _feed(<SeedProfile>[_person])),
    'feed-vacio': () => _shell(0, _feed(const <SeedProfile>[])),
    'conexiones': () => _shell(1, _likes(3)),
    'conexiones-vacio': () => _shell(1, _likes(0)),
    'chats': () => _shell(2, _chats(<Chat>[_chat()])),
    'chats-vacio': () => _shell(2, _chats(const <Chat>[])),
    'chat': () => ChatDetailScreen(
          chatId: 'me_bea',
          currentUid: 'me',
          other: const ProfileSummary(
              uid: 'bea', displayName: 'Beatriz', photoUrl: ''),
          chatService: _Chats(const <Chat>[]),
          matchService: _Matches(0),
          icebreakersEnabled: true,
        ),
    'perfil': () => Scaffold(body: _profile()),
  };

  for (final (String name, Size size, ThemeData theme, double scale)
      in <(String, Size, ThemeData, double)>[
    ('dark', const Size(390, 844), AppTheme.dark, 1),
    ('light', const Size(390, 844), AppTheme.light, 1),
    ('min', const Size(320, 640), AppTheme.dark, 2),
  ]) {
    for (final MapEntry<String, Widget Function()> screen in screens.entries) {
      testWidgets('${screen.key} · $name', (WidgetTester tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final GlobalKey boundary = GlobalKey();
        await tester.pumpWidget(RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            theme: theme,
            debugShowCheckedModeBanner: false,
            builder: (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: TextScaler.linear(scale),
              ),
              child: child!,
            ),
            home: screen.value(),
          ),
        ));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          for (final Element e in find.byType(Image).evaluate()) {
            final ImageProvider image = (e.widget as Image).image;
            if (image is NetworkImage) continue;
            await precacheImage(image, e, onError: (_, __) {});
          }
        });
        await tester.pumpAndSettle();
        const String output = String.fromEnvironment('ATTRA_REVIEW_OUTPUT');
        if (output.isNotEmpty) {
          await tester.runAsync(() async {
            final RenderRepaintBoundary render = boundary.currentContext!
                .findRenderObject()! as RenderRepaintBoundary;
            final ui.Image capture = await render.toImage();
            final ByteData png =
                (await capture.toByteData(format: ui.ImageByteFormat.png))!;
            await Directory(output).create(recursive: true);
            await File('$output/${screen.key}-$name.png')
                .writeAsBytes(png.buffer.asUint8List());
            capture.dispose();
          });
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      });
    }
  }
}

Widget _shell(int index, Widget body) => Scaffold(
      body: SafeArea(child: body),
      bottomNavigationBar: AttraDestinationBar(
        selectedIndex: index,
        onDestinationSelected: (_) {},
        destinations: const <NavigationDestination>[
          NavigationDestination(
              icon: Icon(Icons.explore_outlined), label: 'Descubrir'),
          NavigationDestination(
              icon: Icon(Icons.favorite_border), label: 'Conexiones'),
          NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline), label: 'Chats'),
          NavigationDestination(
              icon: Icon(Icons.person_outline), label: 'Perfil'),
        ],
      ),
    );

Widget _feed(List<SeedProfile> people) => FeedScreen(
      user: null,
      onLoadSeedProfiles: () async => people,
      matchService: _Matches(0),
      chatService: _Chats(const <Chat>[]),
    );

Widget _likes(int count) => LikesReceivedScreen(
      currentUid: 'me',
      matchService: _Matches(count),
      chatService: _Chats(const <Chat>[]),
      summaries: _Summaries(),
      canSeeAllLikes: false,
      onUpgrade: () {},
    );

Widget _chats(List<Chat> chats) => ChatsScreen(
      currentUid: 'me',
      chatService: _Chats(chats),
      matchService: _Matches(0),
      summaries: _Summaries(),
    );

class _Chats implements ChatService {
  _Chats(this.chats);
  final List<Chat> chats;

  @override
  Stream<List<Chat>> observeChats(String uid) =>
      Stream<List<Chat>>.value(chats);

  @override
  Stream<Chat?> observeChatById(String chatId) => Stream<Chat?>.value(_chat());

  @override
  Stream<List<ChatMessage>> observeMessages(String chatId, {int limit = 100}) =>
      Stream<List<ChatMessage>>.value(const <ChatMessage>[
        ChatMessage(
            id: 'b',
            senderId: 'me',
            receiverId: 'bea',
            type: MessageType.text,
            text: 'El sábado me viene perfecto.',
            status: MessageStatus.sent),
        ChatMessage(
            id: 'a',
            senderId: 'bea',
            receiverId: 'me',
            type: MessageType.text,
            text: '¿Te apetece que quedemos esta semana?',
            status: MessageStatus.sent),
      ]);

  @override
  Future<void> markAsRead(String chatId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Matches implements MatchService {
  _Matches(this.count);
  final int count;

  @override
  Stream<List<Like>> observeReceivedLikes(String uid) =>
      Stream<List<Like>>.value(<Like>[
        for (int i = 0; i < count; i++)
          Like(
              fromUid: 'p$i',
              toUid: 'me',
              type: LikeType.like,
              status: LikeStatus.active),
      ]);

  @override
  Stream<List<Like>> observeSentLikes(String uid) =>
      Stream<List<Like>>.value(const <Like>[]);

  @override
  Stream<List<UserMatch>> observeMatches(String uid) =>
      Stream<List<UserMatch>>.value(const <UserMatch>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Summaries implements ProfileSummaryRepository {
  @override
  Future<ProfileSummary> fetch(String uid) async =>
      ProfileSummary(uid: uid, displayName: 'Beatriz', photoUrl: '');

  @override
  ProfileSummary? peek(String uid) => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Chat _chat() => Chat.fromMap('me_bea', <String, dynamic>{
      'matchId': 'me_bea',
      'users': <String>['me', 'bea'],
      'status': 'active',
      'lastMessageType': 'text',
      'lastMessage': '¿Te apetece que quedemos esta semana?',
      'lastMessageSenderId': 'bea',
      'unreadCountByUser': <String, int>{'me': 2},
    });

const SeedProfile _person = SeedProfile(
  id: 'alex',
  displayName: 'Alexandra',
  city: 'Madrid',
  country: 'España',
  bio: 'Me gusta caminar por la ciudad y descubrir lugares nuevos.',
  gender: 'female',
  interestedIn: <String>[],
  orientation: <String>['heterosexual'],
  age: 30,
  jobTitle: 'Diseñadora',
  company: 'Estudio',
  interests: <String>['Arte', 'Senderismo'],
  photoUrl: '',
  isBot: false,
  botProfileVersion: 0,
  botScenario: '',
  seedQualityScore: 100,
  photos: <AdditionalPhoto>[],
  profilePrompts: <PublicPrompt>[
    PublicPrompt(
      id: 'weekend',
      question: 'Mi plan de domingo',
      answer: 'Un paseo largo y una sobremesa todavía más larga.',
    ),
  ],
);

Widget _profile() => HomeScreen(
      user: const AppUser(
        uid: 'me',
        email: 'alejandra.maria.delosangeles@attra.example',
        displayName: 'Alejandra',
        photoUrl: '',
        onboardingCompleted: true,
        profileCompleted: true,
        profileCompletionPercent: 75,
        isBot: false,
        boostBalance: 2,
        swipeBalance: 7,
      ),
      onLogout: () {},
      onLoadProfileState: () async => const ProfileCompletionState(
        percent: 75,
        pendingTasks: <String>['Añadir una foto', 'Completar idiomas'],
        availableRewards: <String>[],
        claimedRewards: <String>[],
        additionalPhotos: <AdditionalPhoto>[],
        prompts: <String>[
          'Una respuesta completa, con espacio para ser yo.',
        ],
        locationPermissionStatus: 'denied',
        locationGranted: false,
      ),
      onUploadAdditionalPhoto: ({
        required Uint8List photoBytes,
        required String fileExtension,
        required String source,
      }) async {},
      onDeleteAdditionalPhoto: (_) async {},
      onReorderPhotos: (_) async {},
      onAddPrompt: (_) async {},
      onClaimReward: (_) async {},
      onLoadSeedProfiles: () async => <SeedProfile>[],
      onDeleteAccount: () async {},
      onLoadProfileRaw: () async => <String, dynamic>{},
      onSetTrait: (ProfileTraitDefinition _, Object? value) async {},
      onSetTraitVisibility: (String _,
          {required bool visibleInProfile,
          required bool useForMatching,
          required bool useForFilters}) async {},
      onLoadProfilePrompts: () async => <ProfilePrompt>[],
      onSaveProfilePrompts: (_) async {},
      onLoadIntroMedia: () async => (audio: null, video: null),
      onUploadIntroAudio: _uploadIntro,
      onDeleteIntroAudio: () async {},
      onUploadIntroVideo: _uploadIntro,
      onDeleteIntroVideo: () async {},
      onOpenSettings: () {},
      onOpenUpgrade: () {},
      onOpenAiVisual: () {},
      onOpenFriendMode: () {},
      onOpenGroups: () {},
      onOpenSafeDate: () {},
      onOpenBoostStore: () {},
      onSetSlowDating: (_) async {},
      currentPlanLabel: 'Pro',
      isProUser: true,
    );

Future<void> _uploadIntro({
  required Uint8List bytes,
  required String contentType,
  required String extension,
  required int durationMs,
}) async {}
