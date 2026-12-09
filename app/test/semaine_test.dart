import 'dart:convert';

import 'package:batch_cooking/core/pictos.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'fixtures/semaines.dart';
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
    expect(find.text('Cuisinée à la session'), findsOneWidget);
    expect(tester.getSize(find.byTooltip('Quand la cuisiner : Dinde tomate')).height, greaterThanOrEqualTo(48));
    await tester.tap(find.byTooltip('Quand la cuisiner : Dinde tomate'));
    await tester.pumpAndSettle();
    // le plan de la semaine 40 commence lundi : mardi est son jour 2
    await tester.tap(find.text('Mardi soir'));
    await tester.pumpAndSettle();
    expect(corps.last, {route: {'portions': 4, 'jour': 2}});
    expect(find.text('Cuisinée mardi soir'), findsOneWidget);
    await tester.tap(find.byTooltip('Ajouter des portions : Dinde tomate'));
    await tester.pumpAndSettle();
    expect(corps.last, {route: {'portions': 6}});
    expect(find.text('Cuisinée mardi soir'), findsOneWidget);
    await tester.tap(find.byTooltip('Quand la cuisiner : Dinde tomate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('À la session'));
    await tester.pumpAndSettle();
    expect(corps.last, {route: {'portions': 6, 'jour': null}});
    expect(find.text('Cuisinée à la session'), findsOneWidget);
    // un soir où personne ne dîne : l'alerte du serveur s'affiche sous la carte
    const alerte = 'Dinde tomate : cuisinée dimanche soir, mais personne ne dîne à la maison ce soir-là';
    expect(find.text(alerte), findsNothing);
    await tester.tap(find.byTooltip('Quand la cuisiner : Dinde tomate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dimanche soir'));
    await tester.pumpAndSettle();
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
    expect(find.text('4/20 portions · 112 € (+13 €) · ≈ 1\u00a0h\u00a035 en batch'), findsOneWidget);
    await tester.tap(find.byTooltip('Ajouter des portions : Dinde tomate'));
    await tester.pumpAndSettle();
    expect(find.textContaining('6/20 portions'), findsOneWidget);

    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();
    expect(find.text('Avant de valider'), findsOneWidget);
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
    // 6 portions sur 3 repas midi (lundi, mardi, jeudi) ; le bandeau s'ouvre sur lundi
    expect(find.textContaining('Dinde tomate · 2 portions'), findsOneWidget);
    expect(picto(Picto.congelateur), findsNothing);
    // le jeudi seul dépasse la garde de 3 j : un flocon, et mercredi soir le rappel pour le sortir
    await tester.tap(find.bySemanticsLabel(RegExp('^Jeudi ')).first);
    // le fondu démarre, puis s'achève : l'ancien jour quitte l'arbre
    await tester.pump();
    await attendre();
    expect(find.textContaining('Dinde tomate · 2 portions'), findsOneWidget);
    expect(picto(Picto.congelateur), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('^Mercredi ')).first);
    await tester.pump();
    await attendre();
    expect(find.text('À sortir du congélateur le soir'), findsOneWidget);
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
    await tester.tap(find.widgetWithText(FilledButton, 'Valider'));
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

  testWidgets('an idea card flags a low or high carbon footprint and out-of-season produce, and says nothing without the fields', (tester) async {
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
      ('Dinde tomate', ['CO2 élevé', 'Hors saison'], ['CO2 faible']),
      ('Tofu satay', ['CO2 faible'], ['CO2 élevé', 'Hors saison']),
      ('Soupe ancienne', <String>[], ['CO2 faible', 'CO2 élevé', 'Hors saison']),
    ]) {
      for (final e in present) {
        expect(find.descendant(of: carte(nom), matching: find.text(e)), findsOneWidget, reason: '$nom $e');
      }
      for (final e in absent) {
        expect(find.descendant(of: carte(nom), matching: find.text(e)), findsNothing, reason: '$nom $e');
      }
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an idea card tells its diet, heat, fridge life and allergens, and what does not suit the household', (tester) async {
    final handle = tester.ensureSemantics();
    await ouvrirAvec(tester, semaineAvecAlertes());
    for (final etiquette in ['Vegan', 'Piquant', 'frigo 2 j', 'arachides', 'soja', 'fruits à coque']) {
      expect(find.descendant(of: carte('Tofu satay'), matching: find.text(etiquette)), findsOneWidget, reason: etiquette);
    }
    // vegan dit déjà végé ; « se congèle », vrai de presque tout, ne départage rien
    expect(find.text('Végé'), findsNothing);
    expect(find.textContaining('se congèle'), findsNothing);
    expect(find.descendant(of: carte('Dinde tomate'), matching: find.text('frigo 3 j')), findsOneWidget);
    expect(find.descendant(of: carte('Tofu satay'), matching: find.text('allergie d\'Emma : arachides')), findsOneWidget);
    // TalkBack ne lit pas « arachides » seul
    expect(find.bySemanticsLabel(RegExp('contient : arachides')), findsOneWidget);
    await accessible(tester);
    handle.dispose();
  });

  testWidgets('a chosen idea that does not suit someone stays in the list and says why Valider is greyed out', (tester) async {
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
    expect(find.descendant(of: carte('Dinde tomate'), matching: find.text('Valider reste grisé tant que cette recette est choisie.')), findsOneWidget);
    expect(find.descendant(of: carte('Tofu satay'), matching: find.text('Alex préfère éviter : piment')), findsOneWidget);
    expect(find.text('Valider reste grisé tant que cette recette est choisie.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Valider')).onPressed, isNull);
    // seul geste pour retirer une recette choisie : une vraie cible, pas l'icône de 28 dp
    expect(tester.getSize(find.byTooltip('Retirer de la sélection : Dinde tomate')), const Size(48, 48));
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
    await tester.tap(find.text('Idées de ton assistant'));
    await tester.pumpAndSettle();
    expect(find.text('Connecter ton assistant'), findsWidgets);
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
    // la carte choisie au-dessus porte son soir de cuisson : celle-ci passe sous la barre
    await tester.ensureVisible(find.descendant(of: carte('Tofu satay'), matching: find.byIcon(LucideIcons.ellipsisVertical)));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: carte('Tofu satay'), matching: find.byIcon(LucideIcons.ellipsisVertical)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pas pour nous…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trop épicé'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'DELETE /semaines/2026-W40/recettes/r2': {'raison': 'Trop épicé'},
    });
    expect(find.text('Tofu satay'), findsNothing);
  });

  // repliés par défaut (une seule ligne) : le détail d'un reste prenait sinon toute la place avant le jour en cours
  testWidgets('les restes de la semaine sont repliés derrière un titre, et le détail apparaît au toucher', (tester) async {
    await ouvrirAvec(tester, semaineAvecCourses());
    expect(find.text('4 restes à finir'), findsOneWidget);
    expect(find.text('riz basmati · 700 g'), findsNothing);
    await tester.tap(find.text('4 restes à finir'));
    await tester.pumpAndSettle();
    expect(find.text('riz basmati · 700 g'), findsOneWidget);
    expect(find.text('au frigo, jusqu\'à la date, 3 jours une fois ouvert'), findsOneWidget);
    // « Modifier la sélection » reste joignable, replié ou non
    expect(find.text('Modifier la sélection'), findsOneWidget);
  });
}
