// La liste de courses en bandes : clair, sombre, petit écran, 200 %, anglais, puis ses états et ses questions.
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/courses.dart';
import 'fixtures/goldens.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  preparerGoldens('courses_golden_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => Intl.defaultLocale = null);

  final samedi = DateTime(2026, 9, 26, 10, 20);

  Future<void> capturer(WidgetTester tester, String nom) async {
    await chargerImages(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nom.png'));
    await accessible(tester);
    expect(tester.takeException(), isNull);
  }

  for (final (nom, taille, sombre, texte, langue, vue) in [
    ('courses', const Size(360, 800), false, 1.0, 'fr', 'rayon'),
    ('courses-entiere', const Size(360, 1500), false, 1.0, 'fr', 'rayon'),
    ('courses-sombre', const Size(360, 800), true, 1.0, 'fr', 'rayon'),
    ('courses-petit', const Size(360, 640), false, 1.0, 'fr', 'rayon'),
    ('courses-200', const Size(360, 2400), false, 2.0, 'fr', 'rayon'),
    ('courses-en', const Size(360, 800), false, 1.0, 'en', 'rayon'),
    ('courses-recette', const Size(360, 1100), false, 1.0, 'fr', 'recette'),
  ]) {
    testWidgets('golden: the shopping list, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
      SharedPreferences.setMockInitialValues({'courses-vue': vue, 'langue': langue});
      await tester.pumpWidget(BatchApp(client: serveurCourses(coursesPleines()), today: samedi));
      await tester.pumpAndSettle();
      await allerAuxCourses(tester);
      await capturer(tester, nom);
    });
  }

  for (final (nom, taille, sombre, texte) in [
    ('courses-vides', const Size(360, 800), false, 1.0),
    ('courses-vides-sombre', const Size(360, 640), true, 1.0),
    ('courses-vides-200', const Size(360, 640), false, 2.0),
  ]) {
    testWidgets('golden: nothing to buy yet, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte);
      await tester.pumpWidget(BatchApp(client: serveurCourses(semaineVide('2026-W40')), today: samedi));
      await tester.pumpAndSettle();
      await allerAuxCourses(tester);
      await capturer(tester, nom);
      // le bouton mène au choix des plats
      await tester.tap(find.text('Choisir les plats'));
      await tester.pumpAndSettle();
      expect(find.text('Choisir les plats'), findsNothing);
    });
  }

  testWidgets('golden: ticked without network, the item stays in place until it is sent', (tester) async {
    ecran(tester, const Size(360, 800));
    await tester.pumpWidget(BatchApp(client: serveurCourses(coursesPleines(), horsLigne: () => true), today: samedi));
    await tester.pumpAndSettle();
    await allerAuxCourses(tester);
    await tester.tap(find.text('épinards frais'));
    await tester.pumpAndSettle();
    await capturer(tester, 'courses-hors-ligne');
  });

  testWidgets('golden: the cupboard and what is already taken, opened', (tester) async {
    ecran(tester, const Size(360, 1700));
    await tester.pumpWidget(
      BatchApp(
        client: serveurCourses(
          coursesPleines(
            ajouts: [
              {'id': 'a1', 'nom': 'pain', 'par': 'Marie', 'coche': false, 'rayon': null},
            ],
          ),
        ),
        today: samedi,
      ),
    );
    await tester.pumpAndSettle();
    await allerAuxCourses(tester);
    await tester.tap(find.bySemanticsIdentifier('placard'));
    await tester.tap(find.bySemanticsIdentifier('pris-fruits-et-légumes'));
    await tester.pumpAndSettle();
    await capturer(tester, 'courses-ouvertes');
  });

  testWidgets('golden: everything bought, then the amount spent', (tester) async {
    ecran(tester, const Size(360, 1500));
    final tout = coursesPleines();
    final noms = [for (final c in (tout['rapport'] as Map)['courses'] as List) (c as Map)['nom'] as String];
    await tester.pumpWidget(BatchApp(client: serveurCourses(coursesPleines(pris: noms)), today: samedi));
    await tester.pumpAndSettle();
    await allerAuxCourses(tester);
    await capturer(tester, 'courses-faites');
    await tester.tap(find.bySemanticsIdentifier('saisir-depense'));
    await tester.pumpAndSettle();
    await capturer(tester, 'depense');
  });

  testWidgets('golden: adding an item', (tester) async {
    ecran(tester, const Size(360, 640));
    await tester.pumpWidget(BatchApp(client: serveurCourses(coursesPleines()), today: samedi));
    await tester.pumpAndSettle();
    await allerAuxCourses(tester);
    await tester.tap(find.bySemanticsIdentifier('courses-ajout'));
    await tester.pumpAndSettle();
    await capturer(tester, 'courses-ajout');
  });
}
