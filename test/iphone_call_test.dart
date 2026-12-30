import 'dart:io';
import 'dart:ui' as ui;

import 'package:attra/main_iphone.dart' as iphone;
import 'package:attra/src/features/calls/call_panel.dart';
import 'package:attra/src/features/calls/call_service.dart';
import 'package:attra/src/features/match/data/match_service.dart';
import 'package:attra/src/features/profile/domain/profile_summary.dart';
import 'package:attra/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lo que solo pasa en un iPhone con la app instalada: permisos antes de
/// entrar, pantalla encendida, altavoz y cámara trasera.
class _Calls extends Fake implements CallService, MatchService {
  _Calls({this.video = false});
  final bool video;
  final actions = <String>[];
  String phase = 'accepted';
  @override
  bool get local => false;
  @override
  bool get pilot => false;

  @override
  Future<CallView> send(String id, String action, int version,
      {int at = 0, bool video = false, bool peer = false}) async {
    if (action != 'read') actions.add(action);
    if (action == 'join') phase = 'active';
    if (action == 'leave') phase = 'decision';
    final now = DateTime.now().millisecondsSinceEpoch;
    return CallView({
      'phase': phase,
      'version': 1,
      'at': now - 1000,
      'now': now,
      'endsAt': now + 180000,
      'proposer': '2',
      'video': this.video,
      'ready': phase == 'active' ? ['1', '2'] : <String>[],
    });
  }

  @override
  Future<RoomKey> credentials(String id, int version) async =>
      throw StateError('sin sala en las pruebas');
}

void main() {
  final boundary = GlobalKey();
  final awake = <bool>[];
  const channel =
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle';

  setUpAll(() async {
    for (final (family, data) in [
      ('Manrope', rootBundle.load('assets/fonts/manrope/Manrope-Variable.ttf')),
      (
        'Roboto',
        File('test/visual/fonts/Roboto-Variable.ttf')
            .readAsBytes()
            .then(ByteData.sublistView)
      ),
      ('MaterialIcons', rootBundle.load('fonts/MaterialIcons-Regular.otf')),
    ]) {
      await (FontLoader(family)..addFont(data)).load();
    }
  });
  setUp(() {
    awake.clear();
    // La caché de fotos solo necesita una carpeta donde escribir.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => Directory.systemTemp.path);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(channel, (message) async {
      // El booleano viaja como 1 (true) o 2 (false) en el códec estándar.
      final bytes = Uint8List.sublistView(message!);
      awake.add(bytes.last == 1);
      return const StandardMessageCodec().encodeMessage(<Object?>[null]);
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMessageHandler(channel, null));

  void phone(WidgetTester t, [Size size = const Size(402, 874)]) {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    t.view.padding = const FakeViewPadding(top: 59, bottom: 34);
    t.view.viewPadding = const FakeViewPadding(top: 59, bottom: 34);
    addTearDown(t.view.reset);
  }

  Future<void> settle(WidgetTester t) async {
    for (int i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 150));
    }
    expect(t.takeException(), isNull);
  }

  Future<void> shot(WidgetTester t, String name) async {
    const output = String.fromEnvironment('ATTRA_REVIEW_OUTPUT');
    if (output.isEmpty) return;
    for (int i = 0; i < 6; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 250)));
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pump();
    await t.runAsync(() async {
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final capture = await render.toImage(pixelRatio: 2);
      final png = (await capture.toByteData(format: ui.ImageByteFormat.png))!;
      await Directory(output).create(recursive: true);
      await File('$output/$name.png').writeAsBytes(png.buffer.asUint8List());
      capture.dispose();
    });
  }

  Future<void> panel(WidgetTester t, _Calls calls, {required bool allowed}) =>
      t.pumpWidget(RepaintBoundary(
          key: boundary,
          child: MaterialApp(
              theme: AppTheme.dark,
              debugShowCheckedModeBanner: false,
              home: CallPanel(
                  id: 'm',
                  uid: '1',
                  service: calls,
                  matches: calls,
                  prepare: ({required bool video}) async => allowed,
                  other: const ProfileSummary(
                      uid: '2', displayName: 'Inés', photoUrl: '')))));

  Future<void> enter(WidgetTester t) async {
    final button = find.text('Entrar en la llamada');
    await t.ensureVisible(button);
    await t.pump();
    await t.tap(button);
    await settle(t);
  }

  testWidgets('Sin permiso no se entra y se ofrece abrir Ajustes', (t) async {
    phone(t);
    final calls = _Calls();
    await panel(t, calls, allowed: false);
    await settle(t);
    await enter(t);
    expect(calls.actions, isEmpty);
    expect(find.text('Abrir Ajustes'), findsOneWidget);
    expect(find.textContaining('necesita el micrófono para'), findsOneWidget);
    await shot(t, '6-permiso');
    // El sondeo periódico no debe borrar el aviso.
    await t.pump(const Duration(seconds: 4));
    await t.pump();
    expect(find.text('Abrir Ajustes'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  for (final video in [false, true]) {
    testWidgets(
        '${video ? 'Vídeo' : 'Voz'}: controles y pantalla encendida solo en '
        'la llamada', (t) async {
      phone(t, video ? const Size(402, 874) : const Size(320, 568));
      final calls = _Calls(video: video);
      await panel(t, calls, allowed: true);
      await settle(t);
      expect(awake, isEmpty);
      await enter(t);
      expect(calls.actions, ['join']);
      expect(awake, [true]);
      expect(find.byTooltip('Usar auricular'),
          video ? findsNothing : findsOneWidget);
      expect(find.byTooltip('Girar cámara'),
          video ? findsOneWidget : findsNothing);
      expect(find.byTooltip('Seguridad').hitTestable(), findsOneWidget);
      await shot(t, video ? '8-video' : '7-voz');
      await t.tap(find.byTooltip('Colgar'));
      await settle(t);
      expect(calls.actions, ['join', 'leave']);
      expect(awake, [true, false]);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Las cuatro pestañas respetan el recorte y la barra inferior',
      (t) async {
    phone(t);
    await t.pumpWidget(
        RepaintBoundary(key: boundary, child: iphone.localSession()));
    await settle(t);
    await shot(t, '1-descubrir');
    for (final (i, name) in [
      (1, '2-likes'),
      (2, '3-llamadas'),
      (3, '4-perfil')
    ]) {
      await t.tap(find.byKey(ValueKey('violet-tab-$i')));
      await settle(t);
      await shot(t, name);
    }
    await t.pumpWidget(const SizedBox());
  });
}
