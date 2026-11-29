import 'package:batch_cooking/cuisine/cuisine_page.dart';
import 'package:batch_cooking/cuisine/gestes.dart';
import 'package:batch_cooking/main.dart';
import 'package:batch_cooking/recettes/doses.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/etapes.dart';
import 'fixtures/foyer.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

String texteEtape(Map<String, dynamic> step, num facteur) => spansEtape(step, facteur, const TextStyle()).map((t) => t.text).join();

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('ticking the current step moves to the recipe\'s next undone step, and jumping back lets anyone untick it', (tester) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    final today = DateTime(2026, 9, 26);
    await tester.pumpWidget(BatchApp(client: fakeServer(calls, withWeek: true, today: today), today: today));
    await tester.pumpAndSettle();
    await ouvrirSession(tester);
    // par défaut : la première recette qui a encore une étape à faire
    expect(find.text('Dinde tomate'), findsWidgets);
    expect(find.textContaining('Étape 1 sur 2'), findsOneWidget);
    expect(find.textContaining('Cuire la sauce tomate'), findsWidgets);

    await tester.tap(find.text('Déjà fait'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.startsWith('PATCH')), ['PATCH /semaines/2026-W40/session/1']);
    expect(find.textContaining('Étape 2 sur 2'), findsOneWidget);
    // le bandeau « Annuler » flotte au-dessus du bouton du bas : on enchaîne sans le refermer

    // revenir sur l'étape déjà faite par son point, et la décocher
    await tester.tap(find.byKey(const ValueKey('etape-point-1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Étape 1 sur 2'), findsOneWidget);
    expect(find.textContaining('Faite'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Annuler'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.startsWith('PATCH')), [
      'PATCH /semaines/2026-W40/session/1',
      'PATCH /semaines/2026-W40/session/1',
    ]);
    expect(find.textContaining('Faite'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('without exact alarms, the first timer explains it may ring late and offers to allow them, once', (tester) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final today = DateTime(2026, 9, 26);
    final rappels = FakeRappels()..alarmesExactes = false;
    final session = [
      etape([
        ['Cuire ', mesure(15, 'min'), '.'],
      ], pour: ['dinde'], minuteurs: [15]),
      etape([
        ['Cuire ', mesure(20, 'min'), '.'],
      ], pour: ['salade'], minuteurs: [20]),
    ];
    await tester.pumpWidget(BatchApp(client: fakeServer([], withWeek: true, today: today, orchestree: session), today: today, rappels: rappels));
    await tester.pumpAndSettle();
    await ouvrirSession(tester);
    await tester.tap(find.text('Lancer 15 min'));
    await tester.pumpAndSettle();
    expect(rappels.minuteursProgrammes, hasLength(1));
    expect(find.text('Dinde tomate étape 1'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^1[45]:\d\d$')), findsOneWidget);
    // d'abord le changement de recette, puis la proposition
    expect(find.text('Tu passes à Salade grecque'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Autoriser'));
    await tester.pumpAndSettle();
    expect(rappels.demandesAlarmes, 1);
    rappels.alarmesExactes = false;
    await tester.tap(find.text('Lancer 20 min'));
    await tester.pumpAndSettle();
    expect(find.text('Autoriser'), findsNothing);
  });

  testWidgets('the arrows move between any step of the recipe, done or not, and switching recipe keeps each one\'s position', (tester) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final today = DateTime(2026, 9, 26);
    await tester.pumpWidget(BatchApp(client: fakeServer([], withWeek: true, today: today), today: today));
    await tester.pumpAndSettle();
    await ouvrirSession(tester);
    expect(find.textContaining('Étape 1 sur 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Étape suivante'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Étape 2 sur 2'), findsOneWidget);
    expect(find.textContaining('Cuire la dinde'), findsWidgets);

    // la salade : une recette différente, sa propre étape 1
    await choisirRecette(tester, 'Salade grecque');
    expect(find.textContaining('Étape 1 sur 1'), findsOneWidget);

    // retour sur la dinde : toujours à l'étape 2 qu'on avait laissée
    await choisirRecette(tester, 'Dinde tomate');
    expect(find.textContaining('Étape 2 sur 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Étape précédente'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Étape 1 sur 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a finished recipe says so and offers the next one with steps left', (tester) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final today = DateTime(2026, 9, 26);
    await tester.pumpWidget(BatchApp(client: fakeServer([], withWeek: true, today: today), today: today));
    await tester.pumpAndSettle();
    await ouvrirSession(tester);
    await choisirRecette(tester, 'Salade grecque');
    await tester.tap(find.text('Fait, suivante'));
    await tester.pumpAndSettle();
    expect(find.text('Recette terminée : Salade grecque.'), findsOneWidget);
    expect(find.text('Fait, suivante'), findsNothing);
    await tester.tap(find.text('Recette suivante : Dinde tomate'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Étape 1 sur 2'), findsOneWidget);
    expect(find.text('Déjà fait'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('finishing a step offline shows it as such and syncs once the network is back', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final today = DateTime(2026, 9, 26);
    final serveur = fakeServer([], withWeek: true, today: today);
    var horsLigne = true;
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async {
          if (r.method == 'PATCH' && r.url.path.startsWith('/semaines/2026-W40/session/') && horsLigne) {
            throw http.ClientException('hors ligne');
          }
          return relayer(serveur, r);
        }),
        today: today,
      ),
    );
    await tester.pumpAndSettle();
    await ouvrirSession(tester);
    await tester.tap(find.text('Déjà fait'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Étape 2 sur 2'), findsOneWidget);
    // l'étape qu'on vient de cocher hors ligne : revenir dessus le montre
    await tester.tap(find.byKey(const ValueKey('etape-point-1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('hors ligne'), findsOneWidget);

    horsLigne = false;
    ScaffoldMessenger.of(tester.element(find.byType(CuisinePage))).hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Réessayer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('hors ligne'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a finished session shows its fridge/freezer labels', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final today = DateTime(2026, 9, 26);
    final session = [
      etape([
        ['Éplucher.'],
      ], pour: ['dinde']),
    ];
    final etiquettes = [
      {'plat': 'dinde', 'nom': 'Dinde tomate', 'frigo': 'à consommer avant le mercredi 11 novembre au soir', 'congelateur': null},
    ];
    await tester.pumpWidget(
      BatchApp(client: fakeServer([], withWeek: true, today: today, orchestree: session, etiquettes: etiquettes), today: today),
    );
    await tester.pumpAndSettle();
    await ouvrirSession(tester);
    await tester.tap(find.text('Fait, suivante'));
    await tester.pumpAndSettle();
    expect(find.text('Session terminée'), findsOneWidget);
    expect(find.text('Étiquettes'), findsOneWidget);
    expect(find.text('Dinde tomate'), findsOneWidget);
    expect(find.text('à consommer avant le mercredi 11 novembre au soir'), findsOneWidget);
    // plus d'étape à cocher : la suite, c'est ce qu'on mange cette semaine
    expect(find.text('Fait, suivante'), findsNothing);
    await tester.tap(find.text('Voir les repas de la semaine'));
    await tester.pumpAndSettle();
    expect(find.text('Session terminée'), findsNothing);
    expect(find.byType(CuisinePage), findsNothing);
  });

  testWidgets('a step shows its quantities scaled to the planned portions, its ingredients and its timer', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final today = DateTime(2026, 9, 26);
    await tester.pumpWidget(BatchApp(client: fakeServer([], withWeek: true, orchestree: orchestree(), today: today), today: today));
    await tester.pumpAndSettle();
    await ouvrirSession(tester);
    // la recette fait 4 portions de base, le plat en sert 6 : les doses montent d'un facteur 1,5, dans la carte et dans la liste
    expect(find.textContaining('450 g'), findsWidgets);
    expect(find.textContaining('300 g'), findsNothing);

    // la mise en place : tous les ingrédients de la recette, aux quantités cuisinées (520 g pour 4 → 780 g pour 6)
    await tester.tap(find.text('Ingrédients'));
    await tester.pumpAndSettle();
    expect(find.text('Ingrédients pour 6 portions'), findsOneWidget);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('780 g')), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator).last).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Fait, suivante'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lancer 30 min'));
    await tester.pumpAndSettle();
    expect(find.text('Dinde tomate étape 2'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^(29|30):\d\d$')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the household memo on a recipe is recalled in cooking mode\'s ingredients sheet', (tester) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final today = DateTime(2026, 9, 26);
    final serveur = fakeServer([], withWeek: true, today: today);
    final avecMemo = {...recette, 'memo': 'Moins de sel'};
    await tester.pumpWidget(
      BatchApp(
        client: MockClient(
          (r) async => switch ('${r.method} ${r.url.path}') {
            'GET /recettes' => json([avecMemo]),
            _ => relayer(serveur, r),
          },
        ),
        today: today,
      ),
    );
    await tester.pumpAndSettle();
    await ouvrirSession(tester);
    await tester.tap(find.text('Ingrédients'));
    await tester.pumpAndSettle();
    expect(find.text('Moins de sel'), findsOneWidget);
  });

  test('a step renders its gestures with the quantities in bold, and its timers as the server derived them', () {
    final step = etape([
      ['Cuire ', dose(400, 'g'), ' de lentilles dans ', mesure(1, 'L'), ' d\'eau (', mesure(15, 'min'), ' / ', mesure(100, '°C'), ')'],
      ['revenir ', dose(1.2, 'kg'), ' d\'oignon.'],
      ['Ajouter ', dose(2, 'cs'), ' d\'huile.'],
    ], minuteurs: [15]);
    const gras = TextStyle(fontWeight: FontWeight.w800);
    final spans = avecQuantites(gestesDe(step)[1], 1, gras);
    expect(spans.map((t) => t.text), ['revenir ', '1,2 kg', ' d\'oignon.']);
    expect(spans.map((t) => t.style), [null, gras, null]);
    expect(avecQuantites(gestesDe(step)[0], 1, gras).map((t) => t.text).join(), 'Cuire 400 g de lentilles dans 1 L d\'eau (15 min / 100 °C)');
    expect(texteEtape(step, 1), 'Cuire 400 g de lentilles dans 1 L d\'eau (15 min / 100 °C) ; revenir 1,2 kg d\'oignon. Ajouter 2 c. à soupe d\'huile.');
    expect(minuteursDe(step), [15]);
    expect(minuteursDe(etape([['Éplucher les oignons.']])), isEmpty);
  });

  test('quantities read like a cook would say them', () {
    expect(quantite({'qte': 0.4, 'unite': 'piece'}), '½');
    expect(quantite({'qte': 0.1, 'unite': 'piece'}), '¼');
    expect(quantite({'qte': 2.5, 'unite': 'piece'}), '2½');
    expect(quantite({'qte': 600, 'unite': 'g'}, facteur: 0.5), '300 g');
    expect(quantite({'qte': 1.25, 'unite': 'cs'}), '1¼ c. à soupe');
    expect(quantite({'qte': 2, 'unite': 'cc'}), '2 c. à café');
  });

  test('small doses read in spoons, at the half spoon, and stay coherent once scaled', () {
    expect(quantite({'qte': 15, 'unite': 'ml'}), '1 c. à soupe');
    expect(quantite({'qte': 30, 'unite': 'ml'}, facteur: 1.5), '3 c. à soupe');
    expect(quantite({'qte': 35, 'unite': 'ml'}), '2½ c. à soupe');
    expect(quantite({'qte': 7.5, 'unite': 'ml'}), '1½ c. à café');
    expect(quantite({'qte': 60, 'unite': 'ml'}), '4 c. à soupe');
    expect(quantite({'qte': 100, 'unite': 'ml'}, facteur: 1.5), '150 ml');
    expect(quantite({'qte': 5, 'unite': 'g'}, gParCs: 18), '1 c. à café');
    expect(quantite({'qte': 15, 'unite': 'g'}, gParCs: 9), '1½ c. à soupe');
    expect(quantite({'qte': 5, 'unite': 'g'}), '5 g');
    expect(quantite({'qte': 80, 'unite': 'g'}, gParCs: 7), '80 g');
  });

  test('step doses follow the portions, temperatures and durations do not', () {
    final step = etape([
      [dose(1.2, 'kg'), ' de riz, ', dose(1000, 'ml'), ' d\'eau, ', dose(2, 'cs'), ' d\'huile'],
      ['four à ', mesure(200, '°C'), ', ', mesure(20, 'min'), ', 2 boîtes'],
    ]);
    expect(texteEtape(step, 1.5), '1,8 kg de riz, 1500 ml d\'eau, 3 c. à soupe d\'huile ; four à 200 °C, 20 min, 2 boîtes');
    // à l'échelle 1, le nombre reste tel qu'écrit ; seules les cuillères sont réécrites
    final petites = etape([
      [dose(300, 'g'), ' de riz, ', dose(1.25, 'kg'), ' de bœuf, ', dose(30, 'ml'), ' d\'huile, ', dose(0.5, 'cc'), ' de sel'],
    ]);
    expect(texteEtape(petites, 1), '300 g de riz, 1,25 kg de bœuf, 2 c. à soupe d\'huile, ½ c. à café de sel');
  });
}
