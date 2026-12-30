import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/core/ui.dart';
import 'package:batch_cooking/main.dart';
import 'package:batch_cooking/recettes/bande_recette.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lucide_icons_flutter/lucide_icons_600.dart';

import 'fixtures/catalogue.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

Future<void> ouvrirRecettes(WidgetTester tester, http.Client client) async {
  tester.view.physicalSize = const Size(1200, 4000);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 26)));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Recettes').last);
  await tester.pumpAndSettle();
}

Finder tuile(String nom) => find.textContaining(nom, findRichText: true);

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('the heart on a recipe page likes it at any time, the « Aimées » filter finds it, and a second tap takes it back', (tester) async {
    final corps = <Map<String, Object?>>[];
    final satayCatalogue = duCatalogue('c1', 'Tofu satay');
    await ouvrirRecettes(tester, serveurCatalogue([], corps, recettes: [{...recette}, satayCatalogue], semaine: semaineAvecCourses()));
    await tester.tap(tuile('Tofu satay'));
    await tester.pumpAndSettle();
    // hors de toute semaine : pas de 👍 / 👎 possible ici, le cœur si
    expect(find.byTooltip('Ajouter aux favoris'), findsOneWidget);
    await tester.tap(find.byTooltip('Ajouter aux favoris'));
    await tester.pumpAndSettle();
    expect(corps.last, {'PUT /recettes/c1/avis': {'avis': 'aime'}});
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, LucideIcons600.heart)).isSelected, isTrue);
    expect(find.byTooltip('Retirer des favoris'), findsOneWidget);
    await accessible(tester);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filtres'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('seulement les aimés'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('seulement les aimés'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voir 1 recette'));
    await tester.pumpAndSettle();
    expect(tuile('Tofu satay'), findsOneWidget);
    expect(tuile('Dinde tomate'), findsNothing);

    await tester.tap(tuile('Tofu satay'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Retirer des favoris'));
    await tester.pumpAndSettle();
    expect(corps.last, {'DELETE /recettes/c1/avis': null});
    expect(find.byTooltip('Ajouter aux favoris'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tuile('Tofu satay'), findsNothing);
    expect(find.text('Aucun plat ne passe tous tes filtres à la fois.'), findsOneWidget);
  });

  testWidgets('the library says which recipes the whole household loves and which ones still need convincing', (tester) async {
    await ouvrirRecettes(
      tester,
      serveurCatalogue(
        [],
        [],
        recettes: [
          duCatalogue('c1', 'Curry', avis: [{'membre': 'Alex', 'avis': 'aime'}, {'membre': 'Marie', 'avis': 'aime'}], avisFoyer: 'match'),
          duCatalogue('c2', 'Gratin', avis: [{'membre': 'Marie', 'avis': 'aime'}], avisFoyer: 'a_convaincre'),
          duCatalogue('c3', 'Soupe'),
        ],
        semaine: semaineAvecCourses(),
      ),
    );
    expect(find.text('Tout le foyer aime'), findsOneWidget);
    expect(find.text('Marie aime'), findsOneWidget);
    expect(find.descendant(of: find.widgetWithText(BandeRecette, 'Tout le foyer aime'), matching: find.text('Curry')), findsOneWidget);
    // aimées d'abord : les deux qu'un membre aime passent devant la soupe
    for (final aimee in ['Curry', 'Gratin']) {
      expect(tester.getTopLeft(tuile(aimee)).dy, lessThan(tester.getTopLeft(tuile('Soupe')).dy));
    }
  });

  testWidgets('editing a catalogue recipe follows its household copy, with its new id, on the recipe page', (tester) async {
    final calls = <String>[];
    final curry = {...duCatalogue('c1', 'Curry de pois chiches'), 'etapes': [{'texte': 'Cuire.', 'min': 10}]};
    final copie = {...curry, 'id': 'c1-foyer', 'catalogue': false, 'auteur': 'Alex'};
    final recettes = [{...recette}, curry];
    await ouvrirRecettes(
      tester,
      serveurCatalogue(
        calls,
        [],
        recettes: recettes,
        semaine: semaineAvecCourses(),
        routes: {
          'PUT /recettes/c1': (_) {
            recettes
              ..remove(curry)
              ..add(copie);
            return json({...copie, 'dans_semaine': false});
          },
        },
      ),
    );
    await tester.tap(tuile('Curry de pois chiches'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Modifier'));
    await tester.pumpAndSettle();
    expect(find.text('Recette du catalogue partagé : tes modifications en feront la version de ton foyer.'), findsOneWidget);
    await tester.ensureVisible(find.text('Enregistrer la recette'));
    await tester.tap(find.text('Enregistrer la recette'));
    await tester.pumpAndSettle();
    expect(find.text('Recette introuvable'), findsNothing);
    expect(find.byTooltip('Ajouter aux favoris'), findsOneWidget);
    // les semaines à venir pointent maintenant sur la copie : relues
    expect(calls.sublist(calls.indexOf('PUT /recettes/c1')), containsAll(['GET /recettes', 'GET /semaines/2026-W40', 'GET /semaines/2026-W41']));
    await tester.tap(find.byTooltip('Ajouter aux favoris'));
    await tester.pumpAndSettle();
    expect(calls.last, 'PUT /recettes/c1-foyer/avis');
  });

  test('a heart from any member makes a recipe liked, next to the old top-and-no-bof rule', () {
    Json r({List<Json> notes = const [], List<Json> avis = const []}) => {'notes': notes, 'avis': avis};
    expect(aimeeDuFoyer(r(avis: [{'membre': 'Marie', 'avis': 'aime'}])), isTrue);
    expect(aimeeDuFoyer(r(avis: [{'membre': 'Marie', 'avis': 'passe'}])), isFalse);
    expect(aimeeDuFoyer(r(notes: [{'note': 'top'}])), isTrue);
    expect(aimeeDuFoyer(r(notes: [{'note': 'top'}, {'note': 'bof'}])), isFalse);
    // une recette lue du cache d'avant le catalogue n'a pas d'avis
    expect(aimeeDuFoyer({'notes': <Json>[]}), isFalse);
  });

  test('the household match matches the server: every phone likes it, or one likes it and nobody passed', () {
    const votants = ['Alex', 'Marie'];
    Json a(String membre, String avis) => {'membre': membre, 'avis': avis};
    expect(avisFoyer([a('Alex', 'aime'), a('Marie', 'aime')], votants), 'match');
    expect(avisFoyer([a('Alex', 'aime')], votants), 'a_convaincre');
    expect(avisFoyer([a('Alex', 'aime'), a('Marie', 'passe')], votants), isNull);
    // Emma n'a pas de téléphone : son avis ne compte pas
    expect(avisFoyer([a('Emma', 'aime')], votants), isNull);
    expect(avisFoyer([], votants), isNull);
  });
}
