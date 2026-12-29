// Découvrir en pleines pages, le premier match, puis la fiche : ses onglets, un allergène, le mémo.
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/main.dart';
import 'package:batch_cooking/recettes/recette_editor.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/goldens.dart';
import 'fixtures/serveur.dart';
import 'fixtures/table.dart';

const _grand = Size(360, 800), _petit = Size(360, 640);

Future<void> _photo(WidgetTester tester, String nom) async {
  await chargerImages(tester);
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nom.png'));
  await accessible(tester);
  expect(tester.takeException(), isNull);
}

Future<void> _recettes(WidgetTester tester) async {
  await tester.pumpWidget(BatchApp(client: serveurTable(), today: DateTime(2026, 9, 26, 19, 22)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('onglet-recettes')));
  await tester.pumpAndSettle();
}

Future<void> _fiche(WidgetTester tester, String repere) async {
  await _recettes(tester);
  final bande = find.byKey(ValueKey('bibliotheque-$repere'));
  await tester.scrollUntilVisible(bande, 150, scrollable: find.byType(Scrollable).first);
  // à demi visible, elle serait sous la barre du bas
  await Scrollable.ensureVisible(tester.element(bande), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(bande);
  await tester.pumpAndSettle();
}

void main() {
  preparerGoldens('fiche_golden_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  for (final (nom, taille, sombre, texte, langue) in [
    ('decouvrir', _grand, false, 1.0, 'fr'),
    ('decouvrir-sombre', _grand, true, 1.0, 'fr'),
    ('decouvrir-petit', _petit, false, 1.0, 'fr'),
    ('decouvrir-200', _grand, false, 2.0, 'fr'),
    ('decouvrir-en', _grand, false, 1.0, 'en'),
  ]) {
    testWidgets('golden: Découvrir, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
      await _recettes(tester);
      await tester.tap(find.bySemanticsIdentifier('decouvrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('decouvrir-passer'));
      await tester.pumpAndSettle();
      await _photo(tester, nom);
    });
  }

  testWidgets('golden: a page being swiped, then the end of the deck', (tester) async {
    ecran(tester, _grand);
    await _recettes(tester);
    await tester.tap(find.bySemanticsIdentifier('decouvrir'));
    await tester.pumpAndSettle();
    await chargerImages(tester);
    final doigt = await tester.startGesture(const Offset(120, 300));
    for (var k = 0; k < 6; k++) {
      await doigt.moveBy(const Offset(22, 2));
    }
    await tester.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/decouvrir-glisser.png'));
    await doigt.up();
    await tester.pumpAndSettle();
    for (var k = 0; k < 6 && find.bySemanticsIdentifier('decouvrir-passer').evaluate().isNotEmpty; k++) {
      await tester.tap(find.bySemanticsIdentifier('decouvrir-passer'));
      await tester.pumpAndSettle();
    }
    await _photo(tester, 'decouvrir-fin');
  });

  for (final (nom, taille, sombre, texte, langue, plat) in [
    ('fiche', _grand, false, 1.0, 'fr', 'dahl-de-lentilles-corail'),
    ('fiche-ajouter', _grand, false, 1.0, 'fr', 'tajine-de-poulet-aux-pois-chiches'),
    ('fiche-allergene', _grand, false, 1.0, 'fr', 'nouilles-sautées-aux-cacahuètes'),
    ('fiche-allergene-sombre', _grand, true, 1.0, 'fr', 'nouilles-sautées-aux-cacahuètes'),
    ('fiche-petit', _petit, false, 1.0, 'fr', 'dahl-de-lentilles-corail'),
    ('fiche-200', const Size(360, 1700), false, 2.0, 'fr', 'nouilles-sautées-aux-cacahuètes'),
    ('fiche-en', _grand, false, 1.0, 'en', 'nouilles-sautées-aux-cacahuètes'),
  ]) {
    testWidgets('golden: the recipe page, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
      await _fiche(tester, plat);
      await _photo(tester, nom);
    });
  }

  for (final (nom, sombre, texte) in [('fiche-etapes', false, 1.0), ('fiche-etapes-sombre', true, 1.0), ('fiche-etapes-200', false, 2.0)]) {
    testWidgets('golden: steps and nutrition, $nom', (tester) async {
      ecran(tester, const Size(360, 1300), sombre: sombre, texte: texte);
      await _fiche(tester, 'dahl-de-lentilles-corail');
      await tester.tap(find.bySemanticsIdentifier('fiche-etapes'));
      await tester.pumpAndSettle();
      await _photo(tester, nom);
      await tester.tap(find.bySemanticsIdentifier('fiche-nutrition'));
      await tester.pumpAndSettle();
      await _photo(tester, nom.replaceFirst('etapes', 'nutrition'));
    });
  }

  testWidgets('golden: the household memo', (tester) async {
    ecran(tester, _petit);
    await _fiche(tester, 'dahl-de-lentilles-corail');
    await tester.tap(find.bySemanticsIdentifier('memo'));
    await tester.pumpAndSettle();
    await _photo(tester, 'fiche-memo');
  });

  for (final (nom, taille, sombre, texte) in [('editeur', const Size(360, 1250), false, 1.0), ('editeur-sombre', _grand, true, 1.0), ('editeur-200', const Size(360, 1700), false, 2.0)]) {
    testWidgets('golden: editing a recipe, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte);
      await _fiche(tester, 'dahl-de-lentilles-corail');
      await tester.tap(find.byTooltip('Modifier'));
      await tester.pumpAndSettle();
      await _photo(tester, nom);
    });
  }

  testWidgets('golden: a new recipe refused by the server says why above the button', (tester) async {
    ecran(tester, _grand);
    await _recettes(tester);
    final s = AppScope.of(tester.element(find.byKey(const ValueKey('onglet-recettes'))));
    Navigator.of(tester.element(find.byKey(const ValueKey('onglet-recettes')))).push(MaterialPageRoute<void>(builder: (_) => AppScope(state: s, child: const RecetteEditor())));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('editeur-enregistrer'));
    await tester.pumpAndSettle();
    await _photo(tester, 'editeur-refus');
  });
}
