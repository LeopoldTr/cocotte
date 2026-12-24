// Foyer : la table, les bandes, une personne, ses allergies, et les pages qui s'ouvrent depuis Foyer.
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/espaces.dart';
import 'fixtures/foyer.dart';
import 'fixtures/goldens.dart';
import 'fixtures/serveur.dart';
import 'fixtures/table.dart';

const _grand = Size(360, 800), _petit = Size(360, 640), _entier = Size(360, 1500);

Map<String, dynamic> _moi() {
  final moi = moiFixture(membres: [camille(), sam(), lina()]);
  final foyer = moi['foyer'] as Map<String, dynamic>;
  foyer['nom'] = 'Foyer de Camille';
  foyer['code'] = 'RY58ZRQX';
  (foyer['reglages'] as Map<String, dynamic>).addAll({'cuisiniers': 1, 'jour_courses': 6, 'lieu_courses': 'supermarche'});
  return moi;
}

Future<void> _photo(WidgetTester tester, String nom) async {
  await chargerImages(tester);
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nom.png'));
  await accessible(tester);
  expect(tester.takeException(), isNull);
}

Future<void> _foyer(WidgetTester tester) async {
  await tester.pumpWidget(BatchApp(client: serveurTable(moi: _moi()), today: DateTime(2026, 9, 26, 19, 40), rappels: FakeRappels(autorise: false)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('onglet-foyer')));
  await tester.pumpAndSettle();
}

Future<void> _toucher(WidgetTester tester, String id) async {
  final cible = find.bySemanticsIdentifier(id);
  if (cible.evaluate().isEmpty) await tester.scrollUntilVisible(cible, 200, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(cible);
  await tester.pumpAndSettle();
  await tester.tap(cible);
  await tester.pumpAndSettle();
}

void main() {
  preparerGoldens('foyer_golden_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(deuxFoyers());
    SharedPreferences.setMockInitialValues({});
  });

  for (final (nom, taille, sombre, texte, langue) in [
    // assez haut pour que la barre ne coupe pas un lien en deux
    ('foyer', Size(360, 840), false, 1.0, 'fr'),
    ('foyer-entier', _entier, false, 1.0, 'fr'),
    ('foyer-sombre', _entier, true, 1.0, 'fr'),
    ('foyer-petit', _petit, false, 1.0, 'fr'),
    ('foyer-200', const Size(360, 2400), false, 2.0, 'fr'),
    ('foyer-en', _entier, false, 1.0, 'en'),
  ]) {
    testWidgets('golden: household, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
      await _foyer(tester);
      await _photo(tester, nom);
    });
  }

  for (final (nom, taille, sombre, texte, langue, chemin) in [
    ('personne', _grand, false, 1.0, 'fr', ['personne-lina']),
    ('personne-entier', _entier, false, 1.0, 'fr', ['personne-lina']),
    ('personne-sombre', _entier, true, 1.0, 'fr', ['personne-lina']),
    ('personne-200', const Size(360, 2600), false, 2.0, 'fr', ['personne-lina']),
    ('personne-autre', _grand, false, 1.0, 'fr', ['personne-sam']),
    ('allergies', _grand, false, 1.0, 'fr', ['personne-lina', 'allergies-modifier']),
    ('allergies-sombre', _grand, true, 1.0, 'fr', ['personne-lina', 'allergies-modifier']),
    ('allergies-200', const Size(360, 2000), false, 2.0, 'fr', ['personne-lina', 'allergies-modifier']),
    ('allergies-en', _grand, false, 1.0, 'en', ['personne-lina', 'allergies-modifier']),
    ('gout', _grand, false, 1.0, 'fr', ['personne-lina', 'ajouter-gout']),
    ('repas-personne', _grand, false, 1.0, 'fr', ['personne-lina', 'profil-repas']),
    ('ajouter-personne', _grand, false, 1.0, 'fr', ['ajouter-personne']),
    ('renommer-foyer', _grand, false, 1.0, 'fr', ['renommer-foyer']),
    ('foyers', _grand, false, 1.0, 'fr', ['foyer-changer']),
    ('foyers-200', _grand, false, 2.0, 'fr', ['foyer-changer']),
    ('oublier-foyer', _grand, false, 1.0, 'fr', ['foyer-changer', 'oublier-foyer-les-arcs']),
    ('organisation', _entier, false, 1.0, 'fr', ['foyer-organisation']),
    ('rappels', _grand, false, 1.0, 'fr', ['foyer-rappels']),
    ('inviter', _grand, false, 1.0, 'fr', ['foyer-inviter']),
    ('assistant', _entier, false, 1.0, 'fr', ['foyer-assistant']),
    ('assistant-sombre', _entier, true, 1.0, 'fr', ['foyer-assistant']),
    ('assistant-200', const Size(360, 2400), false, 2.0, 'fr', ['foyer-assistant']),
    ('langue', _petit, false, 1.0, 'fr', ['langue-fr']),
    ('langue-choisie', _petit, false, 1.0, 'fr', ['langue-en']),
    ('langue-sombre', _petit, true, 1.0, 'fr', ['langue-fr']),
    ('langue-200', _petit, false, 2.0, 'fr', ['langue-fr']),
    ('activite', _grand, false, 1.0, 'fr', ['foyer-activite']),
    ('compte', _grand, false, 1.0, 'fr', ['foyer-compte']),
    ('compte-200', const Size(360, 1200), false, 2.0, 'fr', ['foyer-compte']),
  ]) {
    testWidgets('golden: from the household, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
      await _foyer(tester);
      for (final id in chemin) {
        await _toucher(tester, id);
      }
      await _photo(tester, nom);
    });
  }
}
