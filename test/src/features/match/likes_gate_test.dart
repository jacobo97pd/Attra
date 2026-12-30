import 'package:attra/src/features/chat/data/chat_service.dart';
import 'package:attra/src/features/match/data/match_service.dart';
import 'package:attra/src/features/match/domain/like.dart';
import 'package:attra/src/features/match/domain/user_match.dart';
import 'package:attra/src/features/match/presentation/likes_received_screen.dart';
import 'package:attra/src/features/profile/data/profile_summary_repository.dart';
import 'package:attra/src/features/profile/domain/profile_summary.dart';
import 'package:attra/src/theme/app_theme.dart';
import 'package:attra/src/widgets/attra_violet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// «Ve a todas las personas que te dan like» es la ventaja nº1 que vende el
/// paywall de Attra Plus. Estaba prometida y cobrada, pero sin aplicar: la
/// tenía todo el mundo gratis.
Like _like(String from) => Like(
      fromUid: from,
      toUid: 'me',
      type: LikeType.like,
      status: LikeStatus.active,
    );

class _FakeMatchService implements MatchService {
  @override
  Stream<List<Like>> observeReceivedLikes(String uid) =>
      Stream<List<Like>>.value(<Like>[_like('a'), _like('b'), _like('c')]);

  @override
  Stream<List<Like>> observeSentLikes(String uid) =>
      Stream<List<Like>>.value(const <Like>[]);

  @override
  Stream<List<UserMatch>> observeMatches(String uid) =>
      Stream<List<UserMatch>>.value(const <UserMatch>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PhotoLikes extends _FakeMatchService {
  @override
  Stream<List<Like>> observeReceivedLikes(String uid) =>
      Stream<List<Like>>.value(<Like>[
        const Like(
          fromUid: 'sender',
          toUid: 'me',
          type: LikeType.like,
          status: LikeStatus.active,
          targetType: LikeTargetType.photo,
          targetPhotoId: 'mine',
          targetPhotoUrlSnapshot: 'my-own-photo',
        ),
      ]);
}

class _FakeSummaries implements ProfileSummaryRepository {
  @override
  Future<ProfileSummary> fetch(String uid) async => ProfileSummary(
        uid: uid,
        displayName: 'Perfil $uid',
        photoUrl: '',
      );

  @override
  ProfileSummary? peek(String uid) => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeChatService implements ChatService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _host({required bool canSeeAllLikes, VoidCallback? onUpgrade}) {
  return MaterialApp(
    home: LikesReceivedScreen(
      currentUid: 'me',
      matchService: _FakeMatchService(),
      chatService: _FakeChatService(),
      summaries: _FakeSummaries(),
      canSeeAllLikes: canSeeAllLikes,
      onUpgrade: onUpgrade,
    ),
  );
}

void main() {
  testWidgets(
      'Un like a mi foto nunca presenta mi retrato con el nombre del emisor',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark,
      home: LikesReceivedScreen(
        currentUid: 'me',
        matchService: _PhotoLikes(),
        chatService: _FakeChatService(),
        summaries: _FakeSummaries(),
        canSeeAllLikes: true,
      ),
    ));
    await tester.pumpAndSettle();
    final card = tester.widget<VioletPhoto>(find.byType(VioletPhoto));
    expect(card.name, 'Perfil sender');
    expect(card.url, isEmpty);
  });

  for (final double width in <double>[320, 390]) {
    testWidgets('connections remain readable at $width with 200% text',
        (WidgetTester tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark,
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: LikesReceivedScreen(
          currentUid: 'me',
          matchService: _FakeMatchService(),
          chatService: _FakeChatService(),
          summaries: _FakeSummaries(),
          canSeeAllLikes: true,
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Perfil a'), findsOneWidget);
      expect(find.byTooltip('Descartar like'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('descartar tiene nombre accesible y target de 48 puntos',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    try {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_host(canSeeAllLikes: false));
      await tester.pumpAndSettle();

      final Finder discard = find.byTooltip('Descartar like');
      expect(discard, findsOneWidget);
      expect(
          tester.getSemantics(discard),
          isSemantics(
              tooltip: 'Descartar like', isButton: true, hasTapAction: true));
      expect(tester.getSize(discard).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(discard).height, greaterThanOrEqualTo(48));
      final Finder respond = find.ancestor(
          of: find.text('Responder'), matching: find.byType(InkWell));
      expect(tester.getSize(respond.first).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('Free: solo se revela el primer like y aparece el muro',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    bool upgradeTapped = false;
    await tester.pumpWidget(
      _host(canSeeAllLikes: false, onUpgrade: () => upgradeTapped = true),
    );
    await tester.pumpAndSettle();

    // 3 likes recibidos -> 2 bloqueados.
    expect(
      find.byKey(const ValueKey<String>('locked-like-card')),
      findsNWidgets(2),
    );
    expect(
      find.byKey(const ValueKey<String>('unlock-likes-banner')),
      findsOneWidget,
    );
    // El muro dice cuántos hay ocultos: dato real, no promesa vaga.
    expect(find.textContaining('2 personas más'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('unlock-likes-cta')),
    );
    await tester.tap(find.byKey(const ValueKey<String>('unlock-likes-cta')));
    await tester.pumpAndSettle();
    expect(upgradeTapped, isTrue);
  });

  testWidgets('Plus: se ven todos, sin muro ni tarjetas bloqueadas',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_host(canSeeAllLikes: true));
    await tester.pumpAndSettle();

    expect(
        find.byKey(const ValueKey<String>('locked-like-card')), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('unlock-likes-banner')),
      findsNothing,
    );
  });
}
