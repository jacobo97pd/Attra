import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:attra/src/features/chat/data/chat_service.dart';
import 'package:attra/src/features/chat/domain/chat.dart';
import 'package:attra/src/features/chat/domain/chat_message.dart';
import 'package:attra/src/features/chat/presentation/chat_detail_screen.dart';
import 'package:attra/src/features/connection_lab/presentation/ai_compatibility_screen.dart';
import 'package:attra/src/features/feed/presentation/feed_screen.dart';
import 'package:attra/src/features/match/data/match_service.dart';
import 'package:attra/src/features/match/presentation/date_builder_sheet.dart';
import 'package:attra/src/features/profile/domain/profile_state.dart';
import 'package:attra/src/features/profile/domain/profile_summary.dart';
import 'package:attra/src/features/profile/presentation/profile_strength_card.dart';
import 'package:attra/src/theme/app_theme.dart';
import 'package:attra/src/widgets/attra_alive.dart';
import 'package:attra/src/widgets/attra_attraction.dart';
import 'package:attra/src/widgets/attra_loader.dart';
import 'package:attra/src/widgets/attra_mercury.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// El mercurio dentro de la app: lo que se hace tiene que verse en las gotas.
/// Con `ATTRA_REVIEW_OUTPUT` guarda las capturas.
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

  final GlobalKey boundary = GlobalKey();

  Future<void> shot(WidgetTester t, String name) async {
    expect(t.takeException(), isNull);
    const String output = String.fromEnvironment('ATTRA_REVIEW_OUTPUT');
    if (output.isEmpty) return;
    await t.runAsync(() async {
      final RenderRepaintBoundary render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image capture = await render.toImage(pixelRatio: 2);
      final ByteData png =
          (await capture.toByteData(format: ui.ImageByteFormat.png))!;
      await Directory(output).create(recursive: true);
      await File('$output/$name.png').writeAsBytes(png.buffer.asUint8List());
      capture.dispose();
    });
  }

  Future<void> frames(WidgetTester t, [int count = 26]) async {
    for (int i = 0; i < count; i++) {
      await t.pump(const Duration(milliseconds: 40));
    }
  }

  AttraAttraction piece(WidgetTester t) =>
      t.widget<AttraAttraction>(find.byType(AttraAttraction));
  AttraSwipeSign sign(WidgetTester t, bool like) => t
      .widgetList<AttraSwipeSign>(find.byType(AttraSwipeSign))
      .elementAt(like ? 0 : 1);

  for (final (String name, Size size, ThemeData theme, double scale, bool still)
      in <(String, Size, ThemeData, double, bool)>[
    ('dark', const Size(390, 844), AppTheme.dark, 1, false),
    ('light', const Size(390, 844), AppTheme.light, 1, false),
    ('min', const Size(320, 640), AppTheme.dark, 2, true),
  ]) {
    Future<void> open(WidgetTester t, Widget home) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          theme: theme,
          debugShowCheckedModeBanner: false,
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: still,
              textScaler: TextScaler.linear(scale),
            ),
            child: child!,
          ),
          home: home,
        ),
      ));
      await frames(t);
    }

    Future<void> close(WidgetTester t) async {
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 6));
    }

    testWidgets('deslizar junta o separa las gotas · $name', (t) async {
      await open(
          t,
          FeedScreen(
            user: null,
            onLoadSeedProfiles: () async => <SeedProfile>[_person],
            matchService: _Matches(),
            chatService: _Chats(),
          ));
      final TestGesture finger =
          await t.startGesture(Offset(size.width / 2, size.height * .45));
      await finger.moveBy(const Offset(25, 0));
      await finger.moveBy(const Offset(50, 0));
      await t.pump();
      if (still) {
        // Con movimiento reducido la tarjeta no se mueve y no hay señal.
        expect(sign(t, true).pull, 0);
      } else {
        expect(sign(t, true).pull, inExclusiveRange(0.3, 0.9));
        expect(find.bySemanticsLabel('Me interesa'), findsOneWidget);
        await shot(t, 'gesto-a-$name');
        await finger.moveBy(const Offset(60, 0));
        await t.pump();
        expect(sign(t, true).pull, 1);
        await shot(t, 'gesto-b-$name');
        await finger.moveBy(const Offset(-260, 0));
        await t.pump();
        expect(sign(t, false).pull, -1);
        expect(find.bySemanticsLabel('Paso'), findsOneWidget);
        await shot(t, 'gesto-c-$name');
        await finger.moveBy(const Offset(125, 0));
        await t.pump();
      }
      await finger.moveBy(Offset(still ? -75 : 0, 0));
      await finger.up();
      await frames(t);
      expect(sign(t, true).pull, 0);
      expect(t.takeException(), isNull);
      await close(t);
    });

    testWidgets('el primer mensaje acerca las gotas · $name', (t) async {
      final _Chats chats = _Chats();
      await open(t, _chatScreen(chats));
      expect(piece(t).progress, 0);
      expect(t.widget<AttraBond>(find.byType(AttraBond)).bond, 0);
      await shot(t, 'saludo-a-$name');
      await t.enterText(find.byType(TextField).first, 'Hola, ¿qué tal?');
      await frames(t);
      expect(piece(t).progress, inExclusiveRange(0.4, 0.9));
      await shot(t, 'saludo-b-$name');

      // Un monólogo no acerca; responder, sí.
      chats.messages.add(_talk(mine: 4, theirs: 0));
      await frames(t);
      expect(t.widget<AttraBond>(find.byType(AttraBond)).bond, 0);
      expect(find.byType(AttraAttraction), findsNothing);
      chats.messages.add(_talk(mine: 4, theirs: 3));
      await frames(t);
      expect(t.widget<AttraBond>(find.byType(AttraBond)).bond, 0.5);
      chats.messages.add(_talk(mine: 6, theirs: 7));
      await frames(t);
      expect(t.widget<AttraBond>(find.byType(AttraBond)).bond, 1);
      await shot(t, 'vinculo-$name');
      await close(t);
    });

    testWidgets('crear un plan: cada elección suma · $name', (t) async {
      await open(
          t,
          Scaffold(
            body: Builder(
              builder: (BuildContext context) => TextButton(
                onPressed: () => showDateBuilderSheet(context),
                child: const Text('abrir'),
              ),
            ),
          ));
      await t.tap(find.text('abrir'));
      await frames(t);
      expect(piece(t).progress, 0);
      final Finder options = find.descendant(
          of: find.byType(Wrap), matching: find.byType(GestureDetector));
      await t.ensureVisible(options.first);
      await t.pump();
      await t.tap(options.first);
      await frames(t);
      expect(piece(t).progress, closeTo(0.2, 0.001));
      // La pieza no se va al bajar a las últimas opciones.
      await t.ensureVisible(options.last);
      await t.tap(options.last);
      await frames(t);
      expect(piece(t).progress, closeTo(0.4, 0.001));
      final Rect seen = t.getRect(find.byType(AttraAttraction));
      expect(seen.top, greaterThanOrEqualTo(0));
      expect(seen.bottom, lessThan(size.height));
      await shot(t, 'plan-$name');
      await close(t);
    });

    testWidgets('fuerza del perfil, afinidad y barras · $name', (t) async {
      await open(
          t,
          Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(20),
              children: <Widget>[
                ProfileStrengthCard(
                  percent: 75,
                  pendingTasks: const <String>['Añadir una foto'],
                  onEdit: () {},
                ),
                const SizedBox(height: 24),
                const MercuryProgress(value: 0.62, label: 'Energía'),
                const SizedBox(height: 24),
                const Row(children: <Widget>[
                  AttraSpinner(size: 18),
                  SizedBox(width: 20),
                  AttraSpinner(),
                  SizedBox(width: 20),
                  AttraWaiting(),
                ]),
              ],
            ),
          ));
      await shot(t, 'piezas-$name');
      await open(t, const AiCompatibilityScreen(otherName: 'Beatriz'));
      await shot(t, 'afinidad-$name');
      await close(t);
    });

    testWidgets('las esperas se paran con movimiento reducido · $name',
        (t) async {
      await open(t, const AttraLoadingOverlay(message: 'Subiendo foto…'));
      expect(t.binding.transientCallbackCount, still ? 0 : greaterThan(0));
      await shot(t, 'espera-$name');
      await open(t, const Center(child: AttraSpinner()));
      expect(t.binding.transientCallbackCount, still ? 0 : greaterThan(0));
      await close(t);
    });

    testWidgets('tirar para refrescar · $name', (t) async {
      final Completer<void> data = Completer<void>();
      int calls = 0;
      await open(
          t,
          Scaffold(
            body: AttraRefresh(
              onRefresh: () {
                calls++;
                return data.future;
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: <Widget>[
                  for (int i = 0; i < 40; i++) Text('fila $i')
                ],
              ),
            ),
          ));
      final Finder pill = find.byKey(const ValueKey<String>('attra-refresh'));
      expect(t.getBottomLeft(pill).dy, lessThanOrEqualTo(0));

      TestGesture finger = await t.startGesture(const Offset(200, 200));
      await finger.moveBy(const Offset(0, 30));
      await finger.moveBy(const Offset(0, 40));
      await finger.up();
      await frames(t);
      expect(calls, 0);
      expect(t.getBottomLeft(pill).dy, lessThanOrEqualTo(0));

      finger = await t.startGesture(const Offset(200, 200));
      for (int i = 0; i < 6; i++) {
        await finger.moveBy(const Offset(0, 40));
        await t.pump();
      }
      expect(t.getTopLeft(pill).dy, greaterThan(0));
      await shot(t, 'refresco-$name');
      await finger.up();
      await frames(t);
      expect(calls, 1);
      expect(find.byType(AttraSpinner), findsOneWidget);
      data.complete();
      await t.pumpAndSettle();
      expect(find.byType(AttraSpinner), findsNothing);
      expect(t.getBottomLeft(pill).dy, lessThanOrEqualTo(0));
      await close(t);
    });
  }
}

Widget _chatScreen(_Chats chats) => ChatDetailScreen(
      chatId: 'me_bea',
      currentUid: 'me',
      other: const ProfileSummary(
          uid: 'bea', displayName: 'Beatriz', photoUrl: ''),
      chatService: chats,
      matchService: _Matches(),
      icebreakersEnabled: false,
    );

const List<String> _lines = <String>[
  '¿Te apetece que quedemos esta semana?',
  'El sábado me viene perfecto.',
  'Conozco una librería con café.',
  'Me has convencido con lo de café.',
  '¿A las cinco?',
  'A las cinco.',
];

List<ChatMessage> _talk({required int mine, required int theirs}) =>
    <ChatMessage>[
      for (int i = 0; i < mine + theirs; i++)
        ChatMessage(
          id: 'm$i',
          senderId: i.isEven && i ~/ 2 < theirs || i >= 2 * mine ? 'bea' : 'me',
          receiverId: '',
          type: MessageType.text,
          text: _lines[i % _lines.length],
          status: MessageStatus.sent,
        ),
    ].reversed.toList();

class _Chats implements ChatService {
  final StreamController<List<ChatMessage>> messages =
      StreamController<List<ChatMessage>>.broadcast();

  @override
  Stream<List<ChatMessage>> observeMessages(String chatId,
      {int limit = 100}) async* {
    yield const <ChatMessage>[];
    yield* messages.stream;
  }

  @override
  Stream<List<Chat>> observeChats(String uid) =>
      Stream<List<Chat>>.value(const <Chat>[]);

  @override
  Stream<Chat?> observeChatById(String chatId) =>
      Stream<Chat?>.value(Chat.fromMap('me_bea', <String, dynamic>{
        'matchId': 'me_bea',
        'users': <String>['me', 'bea'],
        'status': 'active',
      }));

  @override
  Future<void> markAsRead(String chatId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Matches implements MatchService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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
);
