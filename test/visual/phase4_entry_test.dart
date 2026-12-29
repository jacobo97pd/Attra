import 'dart:io';
import 'dart:ui' as ui;

import 'package:attra/src/features/auth/presentation/login_screen.dart';
import 'package:attra/src/features/splash/presentation/splash_screen.dart';
import 'package:attra/src/theme/app_theme.dart';
import 'package:attra/src/widgets/attra_attraction.dart';
import 'package:attra/src/widgets/attra_mercury.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Acceso paso a paso. Con `ATTRA_REVIEW_OUTPUT` guarda las capturas.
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

  final GlobalKey boundary = GlobalKey();

  Future<void> shot(WidgetTester t, String name) async {
    expect(t.takeException(), isNull);
    const String output = String.fromEnvironment('ATTRA_REVIEW_OUTPUT');
    if (output.isEmpty) return;
    await t.runAsync(() async {
      for (final Element e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await t.pump();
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

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  AttraAttraction piece(WidgetTester t) =>
      t.widget<AttraAttraction>(find.byType(AttraAttraction));

  for (final (String name, Size size, double scale, bool still)
      in <(String, Size, double, bool)>[
    ('phone', const Size(390, 844), 1, false),
    ('min', const Size(320, 640), 2, false),
    ('still', const Size(390, 844), 1, true),
    ('tablet', const Size(1024, 768), 1, false),
  ]) {
    testWidgets('el acceso reacciona en cada paso · $name', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final ValueNotifier<({bool loading, bool sent, String? error})> state =
          ValueNotifier<({bool loading, bool sent, String? error})>(
              (loading: false, sent: false, error: null));
      final List<String> verified = <String>[];
      await t.pumpWidget(RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          theme: AppTheme.dark,
          debugShowCheckedModeBanner: false,
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: still,
              textScaler: TextScaler.linear(scale),
            ),
            child: child!,
          ),
          home: ValueListenableBuilder<
              ({bool loading, bool sent, String? error})>(
            valueListenable: state,
            builder: (_, v, __) => LoginScreen(
              onGooglePressed: () {},
              onApplePressed: () {},
              onSendPhoneCode: (_) =>
                  state.value = (loading: false, sent: true, error: null),
              onVerifyPhoneCode: (String code) {
                verified.add(code);
                state.value = (loading: true, sent: true, error: null);
              },
              phoneCodeSent: v.sent,
              isLoading: v.loading,
              errorMessage: v.error,
            ),
          ),
        ),
      ));
      await t.pumpAndSettle();
      await shot(t, '1-marca-$name');
      expect(piece(t).scene, AttractionScene.brand);

      // Sin aceptar las condiciones, la pieza acusa el intento.
      await tap(t, find.byKey(const ValueKey<String>('login-phone-button')));
      expect(piece(t).failures, 1);

      await tap(t, find.byType(Checkbox));
      await tap(t, find.byKey(const ValueKey<String>('login-phone-button')));
      await shot(t, '2-numero-vacio-$name');
      await t.enterText(find.byType(TextField), '600 111 222');
      await t.pumpAndSettle();
      expect(piece(t).scene, AttractionScene.approach);
      expect(piece(t).progress, 1);
      await shot(t, '2-numero-$name');

      await tap(t, find.text('Continuar'));
      await t.enterText(find.byType(TextField), '482');
      await t.pumpAndSettle();
      expect(piece(t).scene, AttractionScene.gather);
      expect(verified, isEmpty);
      await shot(t, '3-codigo-$name');

      // La sexta cifra comprueba sola, una única vez.
      await t.enterText(find.byType(TextField), '482913');
      await t.pump();
      expect(verified, <String>['482913']);
      expect(piece(t).waiting, isTrue);
      for (int i = 0; i < 14; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      await shot(t, '4-comprobando-$name');

      final int before = piece(t).failures;
      state.value =
          (loading: false, sent: true, error: 'El código no es correcto.');
      await t.pump();
      expect(piece(t).failures, before + 1);
      for (int i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 45));
      }
      await shot(t, '5-error-$name');
      await t.pumpAndSettle();
      // Queda seleccionado para sustituirlo de una vez.
      final TextEditingController code =
          t.widget<TextField>(find.byType(TextField)).controller!;
      expect(
          code.selection, const TextSelection(baseOffset: 0, extentOffset: 6));
      await t.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('el arranque abre la gota hasta la marca', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(RepaintBoundary(
      key: boundary,
      child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark,
          home: const SplashScreen()),
    ));
    await t.pump(const Duration(milliseconds: 16));
    await shot(t, '0-arranque-a');
    for (int i = 0; i < 3; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    await shot(t, '0-arranque-b');
    for (int i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    await shot(t, '0-arranque-c');
    await t.pumpWidget(const SizedBox.shrink());
  });
}
