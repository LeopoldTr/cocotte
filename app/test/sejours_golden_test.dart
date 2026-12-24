// Les séjours à l'œil : Foyer, prévoir, le bilan, et la semaine de la maison quand on part ; clair, sombre, petit écran, 200 %, anglais.
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/goldens.dart';
import 'fixtures/sejours.dart';
import 'fixtures/serveur.dart';

typedef Etape = Future<void> Function(WidgetTester tester);

Future<void> toucher(WidgetTester tester, String id) async {
  await tester.scrollUntilVisible(find.bySemanticsIdentifier(id), 200, scrollable: find.byType(Scrollable).hitTestable().first);
  await tester.ensureVisible(find.bySemanticsIdentifier(id));
  await tester.pumpAndSettle();
  await tester.tap(find.bySemanticsIdentifier(id));
  await tester.pumpAndSettle();
}

Future<void> foyer(WidgetTester tester) async {
  await tester.tap(find.byType(NavigationDestination).last);
  await tester.pumpAndSettle();
}

Future<void> bandes(WidgetTester tester) async {
  await foyer(tester);
  await tester.scrollUntilVisible(find.bySemanticsIdentifier('ouvrir-sejour'), 200, scrollable: find.byType(Scrollable).hitTestable().first);
  await Scrollable.ensureVisible(tester.element(find.bySemanticsIdentifier('ouvrir-sejour')), alignment: .45);
  await tester.pumpAndSettle();
}

Future<void> prevoir(WidgetTester tester) async {
  await foyer(tester);
  await toucher(tester, 'prevoir-sejour');
}

Future<void> annuler(WidgetTester tester) async {
  await foyer(tester);
  await toucher(tester, 'changer-dates');
  await toucher(tester, 'annuler-sejour');
  await tester.tap(find.bySemanticsIdentifier('confirmer'));
  await tester.pumpAndSettle();
}

void main() {
  preparerGoldens('sejours_golden_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(maisonEtChalet());
    SharedPreferences.setMockInitialValues({});
  });

  final lundi = DateTime(2026, 9, 28, 10), surPlace = DateTime(2026, 9, 30, 18);
  const petit = Size(360, 640), haut = Size(360, 1500), grand = Size(360, 2600);

  for (final (nom, taille, sombre, texte, langue, quand, etape) in <(String, Size, bool, double, String, DateTime, Etape?)>[
    ('sejour-foyer', petit, false, 1, 'fr', lundi, bandes),
    ('sejour-foyer-sombre', petit, true, 1, 'fr', lundi, bandes),
    ('sejour-foyer-200', const Size(360, 1600), false, 2, 'fr', lundi, bandes),
    ('sejour-prevoir', petit, false, 1, 'fr', lundi, prevoir),
    ('sejour-prevoir-entier', const Size(360, 800), false, 1, 'fr', lundi, prevoir),
    ('sejour-prevoir-sombre', haut, true, 1, 'fr', lundi, prevoir),
    ('sejour-prevoir-200', grand, false, 2, 'fr', lundi, prevoir),
    ('sejour-prevoir-en', haut, false, 1, 'en', lundi, prevoir),
    ('sejour-change', petit, false, 1, 'fr', surPlace, annuler),
    ('sejour-change-sombre', petit, true, 1, 'fr', surPlace, annuler),
    ('sejour-change-200', const Size(360, 1400), false, 2, 'fr', surPlace, annuler),
    ('sejour-semaine', haut, false, 1, 'fr', lundi, null),
    ('sejour-semaine-sombre', haut, true, 1, 'fr', lundi, null),
    ('sejour-semaine-200', grand, false, 2, 'fr', lundi, null),
    ('sejour-semaine-en', haut, false, 1, 'en', lundi, null),
  ]) {
    testWidgets('golden: trips, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(BatchApp(client: serveurSejours(semaine: semaineDepart()), today: quand));
      await tester.pumpAndSettle();
      await etape?.call(tester);
      await chargerImages(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nom.png'));
      await accessible(tester);
      expect(tester.takeException(), isNull);
      handle.dispose();
    });
  }

  testWidgets('golden: a week with nobody home', (tester) async {
    ecran(tester, petit);
    await tester.pumpWidget(BatchApp(client: serveurSejours(semaine: semaineSansPersonne()), today: DateTime(2026, 9, 26, 10)));
    await tester.pumpAndSettle();
    await chargerImages(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sejour-vide.png'));
    await accessible(tester);
  });
}
