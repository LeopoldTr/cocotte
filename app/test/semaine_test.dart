import 'dart:convert';

import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/semaines.dart';
import 'fixtures/plan.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('a chosen recipe is cooked at the session until an evening of the plan is set, which portion changes keep and the session takes back', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer([], corps: corps), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await toutesNosRecettes(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dinde tomate'));
    await tester.pumpAndSettle();
    ScaffoldMessenger.of(tester.element(find.byType(NavigationBar))).hideCurrentSnackBar();
    await tester.pumpAndSettle();
    const route = 'PUT /semaines/2026-W40/recettes/r1';
    expect(find.textContaining('Cuisiné '), findsNothing);
    await ouvrirFeuille(tester, 'Dinde tomate');
    expect(tester.getSize(find.byKey(const ValueKey('cuisson-session'))).height, greaterThanOrEqualTo(48));
    // le plan de la semaine 40 commence lundi : mardi est son jour 2
    await tester.tap(find.byKey(const ValueKey('cuisson-mardi')));
    await tester.pumpAndSettle();
    await fermerFeuille(tester);
    expect(corps.last, {route: {'portions': 4, 'jour': 2}});
    expect(find.descendant(of: carte('Dinde tomate'), matching: find.text('Cuisiné mardi soir')), findsOneWidget);
    await tester.tap(find.byTooltip('Ajouter des portions : Dinde tomate'));
    await tester.pumpAndSettle();
    expect(corps.last, {route: {'portions': 6}});
    expect(find.descendant(of: carte('Dinde tomate'), matching: find.text('Cuisiné mardi soir')), findsOneWidget);
    await ouvrirFeuille(tester, 'Dinde tomate');
    await tester.tap(find.byKey(const ValueKey('cuisson-session')));
    await tester.pumpAndSettle();
    await fermerFeuille(tester);
    expect(corps.last, {route: {'portions': 6, 'jour': null}});
    expect(find.textContaining('Cuisiné '), findsNothing);
    // un soir où personne ne dîne : l'alerte du serveur s'affiche sur sa tuile
    const alerte = 'Dinde tomate : cuisinée dimanche soir, mais personne ne dîne à la maison ce soir-là';
    expect(find.text(alerte), findsNothing);
    await ouvrirFeuille(tester, 'Dinde tomate');
    await tester.tap(find.byKey(const ValueKey('cuisson-dimanche')));
    await tester.pumpAndSettle();
    await fermerFeuille(tester);
    expect(corps.last, {route: {'portions': 6, 'jour': 7}});
    expect(find.text(alerte), findsOneWidget);
  });

  testWidgets('choosing a recipe with its portions updates the totals, and validating opens the shopping list', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await toutesNosRecettes(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('2,44\u00a0€/portion'), findsOneWidget);
    await tester.tap(find.text('Dinde tomate'));
    await tester.pumpAndSettle();
    expect(calls.last, 'PUT /semaines/2026-W40/recettes/r1');
    // le SnackBar « Ajoutée » couvrirait sinon la barre collée en bas
    ScaffoldMessenger.of(tester.element(find.byType(NavigationBar))).hideCurrentSnackBar();
    await tester.pumpAndSettle();
    expect(find.text('4 portions sur 20'), findsOneWidget);
    expect(find.text('1 plat, 112,40\u00a0€'), findsOneWidget);
    expect(find.text('13\u00a0€ au-dessus de ton budget'), findsOneWidget);
    await tester.tap(find.byTooltip('Ajouter des portions : Dinde tomate'));
    await tester.pumpAndSettle();
    expect(find.text('6 portions sur 20'), findsOneWidget);

    await tester.tap(find.text('C\'est bon'));
    await tester.pumpAndSettle();
    expect(find.text('Dimanche, un plat au feu'), findsOneWidget);
    expect(find.text('6 portions sur 20 pour 112,40\u00a0€, et 1\u00a0h\u00a035 de cuisine'), findsOneWidget);
    await tester.ensureVisible(find.text('Valider la semaine'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Valider la semaine'));
    // le déroulé en préparation anime un indicateur : on avance le temps à la main, sans attendre que tout s'arrête
    Future<void> attendre() => tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    await attendre();
    expect(calls, contains('POST /semaines/2026-W40/plan'));
    // on reste sur Semaine : « Voir » ouvre les courses depuis le SnackBar
    expect(find.text('Semaine'), findsWidgets);
    expect(find.text('Courses prêtes.'), findsOneWidget);
    await tester.tap(find.text('Voir'));
    await attendre();
    expect(find.text('Courses'), findsWidgets);
    await tester.tap(find.text('Semaine').last);
    await attendre();
    // 6 portions sur 3 repas midi (lundi, mardi, jeudi) ; une bande par jour
    expect(find.text('midi dinde tomate'), findsNWidgets(3));
    await ouvrirLeJour(tester, 'lundi');
    expect(find.text('2 portions'), findsOneWidget);
    expect(find.text('Au congélateur'), findsNothing);
    // le jeudi seul dépasse la garde de 3 j : un flocon, et mercredi soir le rappel pour le sortir
    await ouvrirLeJour(tester, 'jeudi');
    expect(find.text('2 portions'), findsOneWidget);
    expect(find.text('Au congélateur'), findsOneWidget);
    await ouvrirLeJour(tester, 'mercredi');
    expect(find.text('À sortir du congélateur le soir'), findsOneWidget);
    await retourSemaine(tester);
    expect(find.text('Déroulé de cuisine en préparation'), findsNothing);
    // revalider depuis « Modifier la sélection » revient à Ma semaine sans passer par « Voir »
    await tester.ensureVisible(find.text('Modifier la sélection'));
    await tester.tap(find.text('Modifier la sélection'));
    await attendre();
    // le retour Android annule la modification au lieu de fermer l'app
    await tester.binding.handlePopRoute();
    await attendre();
    expect(find.text('Modifier la sélection'), findsOneWidget);
    await tester.tap(find.text('Modifier la sélection'));
    await attendre();
    await tester.tap(find.widgetWithText(FilledButton, 'C\'est bon'));
    await attendre();
    await attendre();
    await tester.tap(find.text('Valider la semaine'));
    await tester.pump();
    await attendre();
    expect(find.text('Modifier la sélection'), findsOneWidget);
    await tester.tap(find.text('Courses').last);
    await attendre();
    // le retour Android depuis un autre onglet revient à Semaine, pas de fermeture de l'app
    await tester.binding.handlePopRoute();
    await attendre();
    expect(find.text('Modifier la sélection'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a dish sheet flags a low or high carbon footprint and out-of-season produce, and says nothing without the fields', (tester) async {
    final dinde = {...recette, 'co2_niveau': 'eleve', 'hors_saison': ['asperge verte']};
    final tofu = {...satay, 'co2_niveau': 'faible', 'hors_saison': <String>[]};
    final soupe = {...satay, 'id': 'r3', 'nom': 'Soupe ancienne'};
    await ouvrirAvec(
      tester,
      {
        ...semaineVide('2026-W40'),
        'portions': 0,
        'propositions': [
          for (final (i, r) in [dinde, tofu, soupe].indexed) {'id': 'p$i', 'recette': r, 'portions': 0, 'alertes': <String>[]},
        ],
      },
      fiches: [dinde, tofu, soupe],
    );
    for (final (nom, present, absent) in [
      ('Dinde tomate', ['CO2 élevé', 'hors saison'], ['CO2 faible']),
      ('Tofu satay', ['CO2 faible'], ['CO2 élevé', 'hors saison']),
      ('Soupe ancienne', <String>[], ['CO2', 'hors saison']),
    ]) {
      await ouvrirFeuille(tester, nom);
      for (final e in present) {
        expect(find.textContaining(e), findsOneWidget, reason: '$nom $e');
      }
      for (final e in absent) {
        expect(find.textContaining(e), findsNothing, reason: '$nom $e');
      }
      await fermerFeuille(tester);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a dish sheet tells its diet, heat, fridge life and allergens, and what does not suit the household', (tester) async {
    final handle = tester.ensureSemantics();
    await ouvrirAvec(tester, semaineAvecAlertes());
    // ce qui ne convient pas se lit sur la tuile, avant de l'ajouter
    expect(find.descendant(of: carte('Tofu satay'), matching: find.text('allergie d\'Emma : arachides')), findsOneWidget);
    await accessible(tester);
    await ouvrirFeuille(tester, 'Tofu satay');
    // vegan dit déjà végé ; « se congèle », vrai de presque tout, ne départage rien
    expect(find.text('Vegan, piquant, 2 jours au frigo'), findsOneWidget);
    expect(find.textContaining('se congèle'), findsNothing);
    expect(find.textContaining('Contient : arachides'), findsOneWidget);
    for (final allergene in ['soja', 'fruits à coque']) {
      expect(find.textContaining(allergene), findsWidgets, reason: allergene);
    }
    await accessible(tester);
    await fermerFeuille(tester);
    await ouvrirFeuille(tester, 'Dinde tomate');
    expect(find.textContaining('3 jours au frigo'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a chosen idea that does not suit someone stays in the list, and the band at the top says why the week cannot be confirmed and removes it', (tester) async {
    final semaine = semaineAvecAlertes();
    // le satay est choisi aussi, avec une simple préférence : absent des erreurs du serveur, il ne bloque rien
    (semaine['propositions'] as List)[1] = {
      'id': 'p2',
      'recette': satay,
      'portions': 4,
      'alertes': ['Alex préfère éviter : piment'],
    };
    await ouvrirAvec(tester, semaine);
    expect(find.descendant(of: carte('Dinde tomate'), matching: find.text('Marie est végétarienne : filet de dinde')), findsOneWidget);
    expect(find.descendant(of: carte('Tofu satay'), matching: find.text('Alex préfère éviter : piment')), findsOneWidget);
    expect(find.text('Ce plat bloque la semaine'), findsOneWidget);
    expect(find.text('1 plat à retirer d\'abord'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'C\'est bon')).onPressed, isNull);
    expect(find.text('Retirer ce plat'), findsOneWidget);
    expect(find.text('Remplacer'), findsOneWidget);
  });

  testWidgets('an empty week offers the assistant, and the ideas it added show up when we come back', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final serveur = fakeServer([]);
    var ajoutees = false;
    var recettesLues = 0;
    await tester.pumpWidget(
      BatchApp(
        client: MockClient(
          (r) async => switch ('${r.method} ${r.url.path}') {
            'GET /recettes' => (recettesLues++, await relayer(serveur, r)).$2,
            'GET /semaines/2026-W40' when ajoutees => json({
              ...semaineVide('2026-W40'),
              'propositions': [
                {'id': 'p1', 'recette': recette, 'portions': 0},
              ],
            }),
            _ => await relayer(serveur, r),
          },
        ),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Dinde tomate'), findsNothing);
    await tester.tap(find.text('Demander à ton assistant'));
    await tester.pumpAndSettle();
    expect(find.text('Ton assistant'), findsWidgets);
    // l'assistant a ajouté ses recettes par le MCP pendant qu'on était sur sa page
    ajoutees = true;
    final avant = recettesLues;
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Dinde tomate'), findsOneWidget);
    // les nouvelles recettes sont relues, sinon leurs fiches ne s'ouvrent pas depuis Ma semaine
    expect(recettesLues, greaterThan(avant));
  });

  testWidgets('dismissing an idea asks why and drops it from the list', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final serveur = fakeServer([]);
    final corps = <Map<String, Object?>>[];
    var semaine = semaineAvecAlertes();
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async {
          final route = '${r.method} ${r.url.path}';
          final body = r.body.isEmpty ? null : jsonDecode(r.body);
          if (r.method != 'GET') corps.add({route: body});
          return switch (route) {
            'GET /recettes' => json([recette, satay]),
            'GET /semaines/2026-W40' => json(semaine),
            'DELETE /semaines/2026-W40/recettes/r2' => () {
              semaine = {...semaine, 'propositions': [(semaine['propositions'] as List).first]};
              return json(semaine);
            }(),
            _ => relayer(serveur, r),
          };
        }),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tofu satay'), findsOneWidget);
    await ouvrirFeuille(tester, 'Tofu satay');
    await tester.tap(find.text('Pas pour nous'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trop épicé').last);
    await tester.pumpAndSettle();
    expect(corps.last, {
      'DELETE /semaines/2026-W40/recettes/r2': {'raison': 'Trop épicé'},
    });
    expect(find.text('Tofu satay'), findsNothing);
  });

  testWidgets('les restes de la semaine tiennent en une bande, et leur détail sur la page du congélateur', (tester) async {
    await ouvrirAvec(tester, {...semaineAvecCourses(), 'depense_reelle': 80});
    expect(find.text('4 restes à finir'), findsOneWidget);
    expect(find.textContaining('riz basmati'), findsNothing);
    expect(find.text('Modifier la sélection'), findsOneWidget);
    await tester.tap(find.text('4 restes à finir'));
    await tester.pumpAndSettle();
    // rien de congelé dans ce plan : la page le dit, et ne passe pas pour un inventaire
    expect(find.text('Rien au congélateur'), findsOneWidget);
    expect(find.textContaining('pas l\'inventaire'), findsOneWidget);
    expect(find.text('700 g'), findsOneWidget);
    expect(find.textContaining('riz basmati'), findsOneWidget);
    expect(find.textContaining('au frigo, jusqu\'à la date, 3 jours une fois ouvert'), findsOneWidget);
  });
}
