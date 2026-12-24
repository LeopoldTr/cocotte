// L'onglet Recettes : la liste en bandes, la recherche, les filtres, rien trouvé.
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/main.dart';
import 'package:batch_cooking/recettes/avis_foyer.dart';
import 'package:batch_cooking/recettes/recettes_page.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/goldens.dart';
import 'fixtures/serveur.dart';
import 'fixtures/table.dart';

Future<void> _ouvrir(WidgetTester tester) async {
  await tester.pumpWidget(BatchApp(client: serveurTable(), today: DateTime(2026, 9, 26, 19, 22)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('onglet-recettes')));
  await tester.pumpAndSettle();
  await chargerImages(tester);
}

void main() {
  preparerGoldens('recettes_golden_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> photo(WidgetTester tester, String nom) async {
    await chargerImages(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nom.png'));
    await accessible(tester);
    expect(tester.takeException(), isNull);
  }

  const grand = Size(360, 800), petit = Size(360, 640);

  for (final (nom, taille, sombre, texte, langue) in [
    ('recettes', grand, false, 1.0, 'fr'),
    ('recettes-sombre', grand, true, 1.0, 'fr'),
    ('recettes-petit', petit, false, 1.0, 'fr'),
    ('recettes-200', const Size(360, 1600), false, 2.0, 'fr'),
    ('recettes-en', grand, false, 1.0, 'en'),
  ]) {
    testWidgets('golden: the recipe list, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
      await _ouvrir(tester);
      await photo(tester, nom);
    });
  }

  for (final (nom, taille, sombre, texte) in [('recettes-filtres', grand, false, 1.0), ('recettes-filtres-sombre', grand, true, 1.0), ('recettes-filtres-200', petit, false, 2.0)]) {
    testWidgets('golden: the filters, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte);
      await _ouvrir(tester);
      await tester.tap(find.bySemanticsIdentifier('filtres'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsIdentifier('filtres-prix-3'));
      if (texte == 1) await tester.tap(find.bySemanticsIdentifier('filtres-temps-45'));
      if (texte == 1) await tester.tap(find.bySemanticsIdentifier('filtres-regime-sansPorc'));
      await tester.pumpAndSettle();
      await photo(tester, nom);
    });
  }

  testWidgets('golden: a search narrowed by two filters, then nothing found', (tester) async {
    ecran(tester, grand);
    await _ouvrir(tester);
    await tester.enterText(find.byType(TextField), 'poulet');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('filtres'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('filtres-prix-3'));
    await tester.tap(find.bySemanticsIdentifier('filtres-regime-sansPorc'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('filtres-voir'));
    await tester.pumpAndSettle();
    await photo(tester, 'recettes-recherche');

    await tester.enterText(find.byType(TextField), 'dahl');
    await tester.tap(find.bySemanticsIdentifier('filtre-actif-regime-sansPorc'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'gratin');
    await tester.pumpAndSettle();
    await photo(tester, 'recettes-rien');
    await tester.tap(find.text('Effacer la recherche'));
    await tester.pumpAndSettle();
    expect(find.text('Dahl de lentilles corail'), findsOneWidget);
  });

  for (final (nom, taille, sombre, texte, langue) in [('match', grand, false, 1.0, 'fr'), ('match-sombre', grand, true, 1.0, 'fr'), ('match-200', petit, false, 2.0, 'fr'), ('match-en', petit, false, 1.0, 'en')]) {
    testWidgets('golden: the first match of the household, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
      await _ouvrir(tester);
      final context = tester.element(find.byType(RecettesPage));
      feterMatch(context, AppScope.of(context).recettes.first).ignore();
      await tester.pumpAndSettle();
      await photo(tester, nom);
    });
  }
}
