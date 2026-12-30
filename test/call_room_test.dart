import 'dart:async';

import 'package:attra/src/features/calls/call_room.dart';
import 'package:attra/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  int tokens = 0, safety = 0, leaves = 0, own = 0, peer = 0;
  setUp(() {
    tokens = safety = leaves = own = peer = 0;
  });

  Widget room({
    bool video = true,
    bool local = true,
    bool waiting = false,
    bool asked = false,
    int remaining = 180,
    double scale = 1,
    Future<({String url, String token})> Function()? connect,
  }) =>
      MaterialApp(
        theme: AppTheme.dark,
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: CallRoom(
              name: 'Inés',
              photoUrl: '',
              video: video,
              local: local,
              credentials: connect ??
                  () async {
                    tokens++;
                    throw StateError('unavailable');
                  },
              remaining: remaining,
              extensionRequested: waiting,
              peerWantsExtension: asked,
              onLeave: () => leaves++,
              onSafety: () => safety++,
              onExtend: () => own++,
              onDemoPeerExtend: () => peer++,
            ),
          ),
        ),
      );

  testWidgets('La simulación no obtiene tokens ni abre medios reales',
      (t) async {
    await t.pumpWidget(room());
    expect(find.text('Simulación · sin cámara ni micrófono'), findsOneWidget);
    expect(find.text('03:00'), findsOneWidget);
    await t.tap(find.byTooltip('Silenciar'));
    await t.tap(find.byTooltip('Apagar cámara'));
    await t.pump();
    expect(find.byTooltip('Encender cámara'), findsOneWidget);
    expect(find.byTooltip('Activar micrófono'), findsOneWidget);
    await t.tap(find.text('Ampliar 3 min'));
    expect(own, 1);
    expect(peer, 0);
    await t.pumpWidget(room(waiting: true, remaining: 114));
    expect(find.text('01:54'), findsOneWidget);
    expect(find.text('Ampliar 3 min'), findsNothing);
    await t.tap(find.text('Simular a Inés · Aceptar'));
    expect(peer, 1);
    await t.pumpWidget(room(asked: true, remaining: 113));
    expect(find.text('Aceptar 3 min más'), findsOneWidget);
    expect(tokens, 0);
    await t.tap(find.byTooltip('Colgar'));
    await t.pump();
    expect(leaves, 1);
    expect(find.byKey(const ValueKey('call-extend')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Audio a 320 puntos, salir y denunciar siguen accesibles al 200%',
      (t) async {
    t.view.physicalSize = const Size(320, 480);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(room(video: false, scale: 2, asked: true));
    expect(find.byTooltip('Apagar cámara'), findsNothing);
    await t.tap(find.byTooltip('Seguridad'));
    await t.tap(find.byTooltip('Colgar'));
    await t.pump();
    expect([safety, leaves, tokens], [1, 1, 0]);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'Un error al obtener credenciales conserva salida, reintento y seguridad',
      (t) async {
    await t.pumpWidget(room(local: false));
    await t.pump();
    expect(tokens, 1);
    expect(find.text('Volver a conectar'), findsOneWidget);
    await t.tap(find.text('Volver a conectar'));
    await t.pump();
    expect(tokens, 2);
    expect(find.textContaining('Simular'), findsNothing);
    await t.tap(find.byTooltip('Seguridad'));
    await t.tap(find.byTooltip('Colgar'));
    expect([safety, leaves], [1, 1]);
  });

  testWidgets('Una respuesta tardía no reactiva una llamada ya cerrada',
      (t) async {
    final request = Completer<({String url, String token})>();
    await t.pumpWidget(room(local: false, connect: () => request.future));
    await t.tap(find.byTooltip('Colgar'));
    await t.pump();
    request.complete((url: '', token: ''));
    await t.pump();
    expect(find.text('Llamada finalizada'), findsOneWidget);
    expect(find.text('Volver a conectar'), findsNothing);
    expect(leaves, 1);
    expect(t.takeException(), isNull);
  });
}
