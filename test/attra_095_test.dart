import 'package:attra/src/features/date_plans/domain/date_plan_rules.dart';
import 'package:attra/src/features/feed/domain/feed_filters.dart';
import 'package:attra/src/features/feed/presentation/violet_cover.dart';
import 'package:attra/src/features/profile/domain/profile_state.dart';
import 'package:attra/src/features/profile/domain/profile_traits_catalog.dart';
import 'package:attra/src/widgets/attra_violet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Conserva preferencias y no negociables sin aplicarlos fuera de Plus',
      () {
    const filters = FeedFilters(
        details: {'eyes': 'green', 'hair': 'black'}, dealbreakers: {'eyes'});
    final saved = FeedFilters.fromPreferences(saved: filters.toSavedMap());
    expect(saved.copyWith(minAge: 26).details, filters.details);
    expect(saved.activeCount, 2);
    expect(saved.isDealbreaker('eyes'), isTrue);
    expect(saved.isDealbreaker('hair'), isFalse);
    expect(saved.withoutPlus().details, isEmpty);
    expect(saved.withoutPlus().dealbreakers, isEmpty);
    for (final key in FeedFilters.detailKeys) {
      expect(ProfileTraitsCatalog.byKey(key)?.options, isNotEmpty, reason: key);
    }
  });

  test('El té se distingue de la última sílaba de monte', () {
    List<PlanCategory> categories(String text) =>
        DatePlanRules.commonCategories(
            aInterests: [], bInterests: [], chatMessages: [text]);
    expect(categories('Un paseo por el monte'),
        isNot(contains(PlanCategory.cafe)));
    expect(categories('¿Tomamos un té?'), contains(PlanCategory.cafe));
  });

  testWidgets('La portada sin audio deja acceder a los detalles y responder',
      (tester) async {
    final person = SeedProfile.fromMap('demo', <String, dynamic>{
      'displayName': 'Inés',
      'city': 'Madrid',
      'age': 28,
      'interests': ['Vinilos'],
    });
    int opened = 0;
    int liked = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: VioletCover(
      person: person,
      onLike: () => liked++,
      onPass: () {},
      onSafety: () {},
      onPrompt: (_) {},
      onExpand: () => opened++,
      header: const VioletTitle('attra'),
      details: (_) => const Scaffold(body: Text('Ficha completa')),
    ))));
    expect(find.byTooltip('Reproducir presentación'), findsNothing);
    await tester.tap(find.text('Ver perfil'));
    await tester.pumpAndSettle();
    expect(opened, 1);
    final more = find.text('Ver todos los detalles y fotos');
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text('Ficha completa'), findsOneWidget);
    Navigator.of(tester.element(find.text('Ficha completa'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Me gusta'));
    expect(liked, 1);
  });

  testWidgets('El match permite cerrar sin abrir chat ni solicitar voz',
      (tester) async {
    bool closed = false;
    await tester.pumpWidget(MaterialApp(
        home: VioletMatch(
      name: 'Inés',
      me: null,
      them: null,
      reason: 'Vinilos',
      close: () => closed = true,
      write: () => fail('Chat no solicitado'),
      voice: () => fail('Voz no solicitada'),
    )));
    final button = find.text('Seguir descubriendo');
    await tester.ensureVisible(button);
    await tester.tap(button);
    expect(closed, isTrue);
  });
}
