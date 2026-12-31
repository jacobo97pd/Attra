import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:attra/src/features/chat/data/chat_service.dart';
import 'package:attra/src/features/feed/presentation/feed_screen.dart';
import 'package:attra/src/features/feed/presentation/violet_cover.dart';
import 'package:attra/src/features/match/data/match_service.dart';
import 'package:attra/src/features/profile/domain/profile_state.dart';
import 'package:attra/src/theme/app_theme.dart';
import 'package:attra/src/widgets/attra_violet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// La fila de filtros antigua no puede asomar en NINGÚN estado del feed nuevo:
/// salía un instante cada vez que se volvía a la pestaña, durante la recarga.
void main() {
  final Finder oldBar = find.byKey(const ValueKey<String>('feed-filter-bar'));
  final Finder brand = find.byType(VioletTitle);
  final Finder filters = find.byTooltip('Filtros');

  setUpAll(() async {
    for (final (String family, Future<ByteData> data) in [
      (
        'Manrope',
        File('test/visual/fonts/Roboto-Variable.ttf')
            .readAsBytes()
            .then(ByteData.sublistView)
      ),
      ('MaterialIcons', rootBundle.load('fonts/MaterialIcons-Regular.otf')),
    ]) {
      await (FontLoader(family)..addFont(data)).load();
    }
  });

  Future<void> shot(WidgetTester t, String name) async {
    const output = String.fromEnvironment('ATTRA_REVIEW_OUTPUT');
    if (output.isEmpty) return;
    final box = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey<String>('shot')));
    await t.runAsync(() async {
      final image = await box.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await Directory(output).create(recursive: true);
      await File('$output/$name.png').writeAsBytes(png!.buffer.asUint8List());
    });
  }

  for (final (String mode, ThemeData theme) in [
    ('oscuro', AppTheme.dark),
    ('claro', AppTheme.light),
  ]) {
    for (final Size size in const [Size(402, 874), Size(320, 568)]) {
      testWidgets('$mode $size: cargar y recargar no enseña los filtros viejos',
          (t) async {
        _phone(t, size);
        final loads = <Completer<List<SeedProfile>>>[];
        Widget host(int token) => _host(theme, token, () {
              loads.add(Completer<List<SeedProfile>>());
              return loads.last.future;
            });
        await t.pumpWidget(host(0));
        await t.pump(const Duration(milliseconds: 300));
        expect(find.byType(VioletCoverSkeleton), findsOneWidget);
        expect(oldBar, findsNothing);
        final Rect loadingBrand = t.getRect(brand);
        final Rect loadingFilters = t.getRect(filters);
        await shot(t, 'carga-$mode-${size.width.round()}');

        loads.last.complete(<SeedProfile>[_profile]);
        await t.pumpAndSettle();
        expect(find.byType(VioletCover), findsOneWidget);
        expect(oldBar, findsNothing);
        // La cabecera está quieta: mismo sitio cargando que con la ficha.
        expect(t.getRect(brand), loadingBrand);
        expect(t.getRect(filters), loadingFilters);
        await shot(t, 'ficha-$mode-${size.width.round()}');

        // Volver a la pestaña: el shell sube el token y el feed recarga.
        await t.pumpWidget(host(1));
        for (int i = 0; i < 6; i++) {
          await t.pump(const Duration(milliseconds: 50));
          expect(oldBar, findsNothing);
          expect(t.getRect(brand), loadingBrand);
        }
        expect(loads, hasLength(2));
        loads.last.complete(const <SeedProfile>[]);
        await t.pumpAndSettle();
        expect(oldBar, findsNothing);
        expect(brand, findsOneWidget);
        expect(filters.hitTestable(), findsOneWidget);
        await shot(t, 'vacio-$mode-${size.width.round()}');
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('con error tampoco vuelve la fila antigua', (t) async {
    _phone(t, const Size(402, 874));
    await t.pumpWidget(
        _host(AppTheme.dark, 0, () async => throw StateError('sin red')));
    await t.pumpAndSettle();
    expect(find.text('Reintentar'), findsOneWidget);
    expect(oldBar, findsNothing);
    expect(filters.hitTestable(), findsOneWidget);
  });

  testWidgets('los filtros rápidos siguen a mano tocando la marca', (t) async {
    _phone(t, const Size(402, 874));
    await t.pumpWidget(
        _host(AppTheme.dark, 0, () async => <SeedProfile>[_profile]));
    await t.pumpAndSettle();
    await t.tap(brand);
    await t.pumpAndSettle();
    expect(oldBar, findsOneWidget);
  });
}

void _phone(WidgetTester t, Size size) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.view.padding = const FakeViewPadding(top: 54);
  addTearDown(t.view.reset);
}

Widget _host(ThemeData theme, int token,
        Future<List<SeedProfile>> Function() load) =>
    RepaintBoundary(
      key: const ValueKey<String>('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: Scaffold(
          body: FeedScreen(
            violetCover: true,
            user: null,
            onLoadSeedProfiles: load,
            matchService: _Matches(),
            chatService: _Chats(),
            reloadToken: token,
            headerActions: <Widget>[
              IconButton(
                  onPressed: () {},
                  icon: const Icon(Icons.notifications_none_rounded)),
            ],
          ),
        ),
      ),
    );

const SeedProfile _profile = SeedProfile(
  id: 'zoe',
  displayName: 'Zoe',
  city: 'Madrid',
  country: 'España',
  bio: 'Me gusta caminar por la ciudad.',
  gender: 'female',
  interestedIn: <String>[],
  orientation: <String>['heterosexual'],
  age: 30,
  jobTitle: 'Diseñadora',
  company: '',
  interests: <String>['Arte'],
  photoUrl: '',
  isBot: false,
  botProfileVersion: 0,
  botScenario: '',
  seedQualityScore: 100,
  photos: <AdditionalPhoto>[],
);

class _Matches implements MatchService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Chats implements ChatService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
