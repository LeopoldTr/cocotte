// Un double appui n'agit jamais sur un écran qu'on n'a pas encore vu : le second coup ne compte pas, sur chaque bouton du bas qui en amène un autre (la cuisine : cuisine_double_toucher_test.dart).
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/catalogue.dart';
import 'fixtures/courses.dart';
import 'fixtures/foyer.dart';
import 'fixtures/goldens.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  preparerGoldens('double_appui_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> ouvrir(WidgetTester tester, http.Client client) async {
    ecran(tester, const Size(360, 740));
    await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
  }

  Finder id(String nom) => find.bySemanticsIdentifier(nom);

  // deux coups au même endroit ; ms : l'écart entre les deux
  Future<void> deuxCoups(WidgetTester tester, Finder bouton, int ms) async {
    final place = tester.getCenter(bouton);
    await tester.tapAt(place);
    for (var t = 0; t < ms; t += 20) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.tapAt(place);
    await tester.pumpAndSettle();
  }

  for (final ms in [100, 200, 300]) {
    testWidgets('questionnaire: no question is skipped, nor the last page, $ms ms', (tester) async {
      final calls = <String>[];
      await ouvrir(tester, fakeServer(calls, moi: nouveauFoyer()));
      await deuxCoups(tester, id('questionnaire-suivant'), ms);
      expect(find.text('2 sur 8'), findsOneWidget);
      for (var n = 3; n <= 7; n++) {
        await tester.tap(id('questionnaire-suivant'));
        await tester.pumpAndSettle();
      }
      expect(find.text('7 sur 8'), findsOneWidget);
      await deuxCoups(tester, id('questionnaire-suivant'), ms);
      expect(find.text('8 sur 8'), findsOneWidget);
    });

    testWidgets('choosing: the week is not validated before its summary is read, $ms ms', (tester) async {
      final calls = <String>[];
      await ouvrir(tester, serveurCatalogue(calls, [], recettes: [{...recette}], semaine: semaineChoisie([recette])));
      await deuxCoups(tester, id('valider'), ms);
      expect(calls.where((c) => c.endsWith('/plan')), isEmpty);
      expect(id('valider-semaine'), findsOneWidget);
    });

    testWidgets('discovering: the next card is not rated, nor its end left, $ms ms', (tester) async {
      final corps = <Map<String, Object?>>[];
      final cartes = [for (final n in ['c1', 'c2']) duCatalogue(n, 'Plat $n')];
      await ouvrir(tester, serveurCatalogue([], corps, recettes: [{...recette}], decouvrir: () => cartes, semaine: semaineChoisie([recette])));
      await tester.tap(find.byKey(const ValueKey('onglet-recettes')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Découvrir des recettes'));
      await tester.pumpAndSettle();
      await deuxCoups(tester, id('decouvrir-aime'), ms);
      expect(corps, [{'PUT /recettes/c1/avis': {'avis': 'aime'}}]);
      await deuxCoups(tester, id('decouvrir-aime'), ms);
      expect(id('decouvrir-fin'), findsOneWidget);
    });

    for (final (quoi, semaine, ouvre, champ, texte, bouton) in [
      ('an item', coursesPleines(), 'courses-ajout', 'champ-article', 'piles', 'courses-ajouter'),
      ('what was spent', {...coursesPleines(), 'depense_reelle': 40}, 'saisir-depense', 'champ-depense', '42', 'depense-enregistrer'),
    ]) {
      testWidgets('shopping: noting $quoi touches nothing on the list under the button, $ms ms', (tester) async {
        final coches = <String>[];
        final serveur = serveurCourses(semaine);
        final client = MockClient((r) {
          if (r.method == 'PUT' && r.url.path.contains('/courses/')) coches.add(r.url.pathSegments.last);
          return relayer(serveur, r);
        });
        await ouvrir(tester, client);
        await allerAuxCourses(tester);
        await tester.tap(id(ouvre));
        await tester.pumpAndSettle();
        await tester.enterText(find.descendant(of: id(champ), matching: find.byType(TextField)), texte);
        // le clavier tient le bouton au milieu de l'écran, au-dessus des lignes de la liste, puis se referme
        tester.view.viewInsets = FakeViewPadding(bottom: 300 * tester.view.devicePixelRatio);
        await tester.pumpAndSettle();
        final place = tester.getCenter(id(bouton));
        await tester.tapAt(place);
        tester.view.resetViewInsets();
        for (var t = 0; t < ms; t += 20) {
          await tester.pump(const Duration(milliseconds: 20));
        }
        await tester.tapAt(place);
        await tester.pumpAndSettle();
        expect(id(champ), findsNothing);
        expect(coches, isEmpty);
      });
    }
  }
}
