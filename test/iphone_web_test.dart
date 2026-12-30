import 'package:attra/main_iphone.dart' as iphone;
import 'package:attra/src/widgets/attra_violet.dart';
import 'package:attra/src/features/feed/presentation/violet_cover.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> settle(WidgetTester t) async {
  for (int i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
  expect(t.takeException(), isNull);
}

Future<void> start(WidgetTester t, {bool allProfiles = false}) async {
  t.view.physicalSize = const Size(402, 874);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(iphone.localSession(allProfiles: allProfiles));
  await settle(t);
  expect(find.byType(VioletCover), findsOneWidget);
  expect(t.getSize(find.byType(VioletDock)).height, lessThan(120));
}

void main() {
  testWidgets('Pantalla compacta al 200% · bandeja y propuesta de llamada',
      (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(iphone.localSession());
    await settle(t);
    expect(find.byTooltip('Filtros'), findsOneWidget);
    for (final i in [1, 3, 2]) {
      await t.tap(find.byKey(ValueKey('violet-tab-$i')));
      await settle(t);
    }
    await t.drag(find.byType(ListView).last, const Offset(0, -180));
    await settle(t);
    final confirmed = find.text('Confirmada');
    expect(confirmed, findsOneWidget);
    await t.ensureVisible(confirmed);
    await t.pump();
    await t.tap(confirmed);
    await settle(t);
    final schedule = find.text('Simular la hora acordada');
    await t.ensureVisible(schedule);
    await t.pump();
    expect(find.byTooltip('Seguridad').hitTestable(), findsOneWidget);
    await t.tap(schedule);
    await settle(t);
    expect(find.text('Entrar en la llamada'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('iPhone · recorrer las cuatro pestañas y abrir una ficha',
      (t) async {
    await start(t);
    for (final i in [1, 2, 3, 0]) {
      await t.tap(find.byKey(ValueKey('violet-tab-$i')));
      await settle(t);
      expect(t.widget<VioletDock>(find.byType(VioletDock)).selectedIndex, i);
    }
    await t.tap(find.text('Ver perfil'));
    await settle(t);
    expect(find.text('Mi domingo ideal'), findsOneWidget);
    await t.tap(find.byTooltip('Volver'));
    await settle(t);
    await t.tap(find.byTooltip('Pasar'));
    await settle(t);
    expect(find.byType(VioletCover), findsOneWidget);
  });
  testWidgets('iPhone · match, voz, prórroga mutua y decisión privada',
      (t) async {
    await start(t);
    final person = t.widget<VioletCover>(find.byType(VioletCover)).person;
    Future<void> trigger(String text) async {
      final button = find.text(text);
      expect(button, findsOneWidget);
      await t.ensureVisible(button);
      await t.pump();
      await t.tap(button);
      await settle(t);
    }

    await t.tap(find.byTooltip('Me gusta'));
    await settle(t);
    expect(find.byType(VioletMatch), findsOneWidget,
        reason: person.displayName);
    await trigger('Proponer llamada');
    expect(find.byKey(const ValueKey('chat-composer')), findsNothing);
    await trigger('Enviar propuesta');
    expect(find.byTooltip('Colgar'), findsNothing);
    await trigger('Aceptar');
    await trigger('Entrar en la llamada');
    expect(find.byTooltip('Colgar'), findsNothing);
    await trigger('Entrar');
    expect(find.byTooltip('Colgar'), findsOneWidget);
    await trigger('Ampliar 3 min');
    await trigger('Simular a ${person.displayName} · Aceptar');
    await t.tap(find.byTooltip('Colgar'));
    await settle(t);
    await trigger('Quiero repetir');
    expect(find.text('Simular respuesta de ${person.displayName}'),
        findsOneWidget);
    await trigger('Repetir');
    expect(find.text('Enviar propuesta'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('La galería cambia de foto sin cambiar de persona', (t) async {
    await start(t);
    final cover = find.byType(VioletCover);
    final first = t.widget<VioletCover>(cover).person;
    final photo =
        find.descendant(of: cover, matching: find.byType(VioletPhoto));
    expect(t.widget<VioletPhoto>(photo).url, first.primaryPhotoUrl);
    await t.tapAt(const Offset(320, 300));
    await settle(t);
    expect(t.widget<VioletPhoto>(photo).url, first.galleryUrls[1]);
    expect(t.widget<VioletCover>(cover).person.id, first.id);
    await t.tapAt(const Offset(80, 300));
    await settle(t);
    expect(t.widget<VioletPhoto>(photo).url, first.primaryPhotoUrl);
  });

  testWidgets(
      'La sesión de nueve perfiles recorre las nueve fichas sin repetirlas',
      (t) async {
    await start(t, allProfiles: true);
    final ids = <String>{};
    final photos = <String>{};
    final jobs = <String>{};
    final bios = <String>{};
    for (var i = 0; i < 9; i++) {
      final person = t.widget<VioletCover>(find.byType(VioletCover)).person;
      expect(ids.add(person.id), isTrue);
      expect(bios.add(person.bio), isTrue);
      expect(jobs.add(person.jobTitle), isTrue);
      expect(person.galleryUrls.length, greaterThanOrEqualTo(2));
      expect(person.profilePrompts.length, 2);
      for (final url in person.galleryUrls) {
        expect(photos.add(url), isTrue);
      }
      await t.tap(find.byTooltip('Pasar'));
      await settle(t);
    }
    expect(photos.length, 20);
    expect(find.byType(VioletCover), findsNothing);
  });
}
