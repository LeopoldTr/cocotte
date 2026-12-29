// Choisir ses plats, être bloqué par un allergène, composer, ne rien trouver, relire avant de valider : clair, sombre, petit écran, 200 %, anglais.
import 'dart:async';

import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/goldens.dart';
import 'fixtures/plan.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

const _tel = Size(360, 800), _petit = Size(360, 640);
const _haut = Size(360, 1000);

void main() {
  preparerGoldens('choix_golden_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> ouvrir(WidgetTester tester, MockClient client) async {
    await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 26, 20)));
    await tester.pumpAndSettle();
  }

  Future<void> comparer(WidgetTester tester, String nom) async {
    final handle = tester.ensureSemantics();
    await chargerImages(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nom.png'));
    await accessible(tester);
    expect(tester.takeException(), isNull);
    handle.dispose();
  }

  const bloque = {'dahl', 'nouilles'};
  const quatre = {'dahl', 'chili', 'tajine', 'patate'};
  // _haut : la bande du total n'y coupe aucun nom de plat, dont le contraste se mesurerait contre elle
  for (final (nom, taille, sombre, texte, langue, choisis) in [
    ('choix', _tel, false, 1.0, 'fr', quatre),
    ('choix-sombre', _tel, true, 1.0, 'fr', quatre),
    ('choix-petit', _petit, false, 1.0, 'fr', quatre),
    ('choix-200', const Size(360, 1800), false, 2.0, 'fr', quatre),
    ('choix-en', _haut, false, 1.0, 'en', <String>{}),
    ('choix-bloque', _haut, false, 1.0, 'fr', bloque),
    ('choix-bloque-sombre', _petit, true, 1.0, 'fr', bloque),
    ('choix-bloque-200', _tel, false, 2.0, 'fr', bloque),
  ]) {
    testWidgets('golden: choosing the dishes, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
      await ouvrir(tester, serveurPlan(semaineAChoisir(choisis: choisis)));
      await comparer(tester, nom);
    });
  }

  for (final (nom, taille, sombre, texte, langue) in [
    ('valider', const Size(360, 1000), false, 1.0, 'fr'),
    ('valider-sombre', _petit, true, 1.0, 'fr'),
    ('valider-200', const Size(360, 2400), false, 2.0, 'fr'),
    ('valider-en', _tel, false, 1.0, 'en'),
  ]) {
    testWidgets('golden: before confirming, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
      await ouvrir(tester, serveurPlan(semaineAChoisir()));
      await tester.tap(find.bySemanticsIdentifier('valider'));
      await tester.pumpAndSettle();
      await comparer(tester, nom);
    });
  }

  for (final (nom, taille, sombre, texte) in [('plat', _tel, false, 1.0), ('plat-sombre', _petit, true, 1.0), ('plat-200', _tel, false, 2.0)]) {
    testWidgets('golden: the sheet of a dish to choose, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte);
      await ouvrir(tester, serveurPlan(semaineAChoisir()));
      await tester.scrollUntilVisible(find.byKey(const ValueKey('plat-patate')), 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('plat-patate')));
      await tester.pumpAndSettle();
      await comparer(tester, 'choix-$nom');
    });
  }

  for (final (nom, taille, sombre, texte, langue) in [
    ('impossible', _tel, false, 1.0, 'fr'),
    ('impossible-sombre', _petit, true, 1.0, 'fr'),
    ('impossible-200', _petit, false, 2.0, 'fr'),
    ('impossible-en', _petit, false, 1.0, 'en'),
  ]) {
    testWidgets('golden: no week fits, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
      final serveur = serveurPlan(semaineVide('2026-W40'));
      const erreur = {'erreurs': ['aucune semaine ne tient'], 'raison': 'le budget de 40 € est trop bas, la semaine la moins chère trouvée coûte 52 €'};
      await ouvrir(tester, MockClient((r) async => r.url.path.endsWith('/proposer') ? json(erreur, 422) : relayer(serveur, r)));
      await comparer(tester, 'choix-$nom');
    });
  }

  // la semaine d'avant, pas encore notée
  Map<String, Object?> passee() => {...semainePleine(), 'semaine': '2026-W39'};
  for (final (nom, taille, sombre, texte) in [('avis', _tel, false, 1.0), ('avis-sombre', _petit, true, 1.0), ('avis-200', _tel, false, 2.0)]) {
    testWidgets('golden: last week still to rate, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte);
      await ouvrir(tester, serveurPlan(semaineAChoisir(), {'GET /semaines/2026-W39': passee}));
      await tester.scrollUntilVisible(find.byKey(const ValueKey('aime-chili')), 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await comparer(tester, 'choix-$nom');
    });
  }

  for (final (nom, taille, sombre, texte) in [('ecarter', _tel, false, 1.0), ('ecarter-sombre', _petit, true, 1.0), ('ecarter-200', _tel, false, 2.0)]) {
    testWidgets('golden: why a dish is not for us, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte);
      await ouvrir(tester, serveurPlan(semaineAChoisir()));
      await tester.scrollUntilVisible(find.byKey(const ValueKey('plat-patate')), 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('plat-patate')));
      await tester.pumpAndSettle();
      final action = find.bySemanticsIdentifier('pas-pour-nous');
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
      await comparer(tester, 'choix-$nom');
    });
  }

  testWidgets('golden: all our recipes, to add one', (tester) async {
    ecran(tester, _tel);
    await ouvrir(tester, serveurPlan(semaineAChoisir()));
    await toutesNosRecettes(tester);
    await comparer(tester, 'choix-bibliotheque');
  });

  testWidgets('golden: the week being composed', (tester) async {
    ecran(tester, _tel);
    final serveur = serveurPlan(semaineVide('2026-W40'));
    final attente = Completer<http.Response>();
    await ouvrir(tester, MockClient((r) async => r.url.path.endsWith('/proposer') ? attente.future : relayer(serveur, r)));
    await comparer(tester, 'choix-composition');
    attente.complete(json(semaineAChoisir()));
    await tester.pumpAndSettle();
  });
}
