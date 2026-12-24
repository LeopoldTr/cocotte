import 'package:batch_cooking/core/cocotte.dart';
import 'package:batch_cooking/core/icones.dart';
import 'package:batch_cooking/cuisine/cuisine_page.dart';
import 'package:batch_cooking/cuisine/etape.dart';
import 'package:batch_cooking/cuisine/recette_cuisine.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/etapes.dart';
import 'fixtures/serveur.dart';

// L'étape affichée : ses minuteurs, ses points, ses ingrédients dans le texte, et ce qui a quitté l'écran.
void main() {
  final today = DateTime(2026, 9, 26);

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> ouvrir(WidgetTester tester, {List<Map<String, Object?>>? session, List<String>? calls, List<Map<String, Object?>>? corps}) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(BatchApp(client: fakeServer(calls ?? [], withWeek: true, today: today, orchestree: session, corps: corps), today: today));
    await tester.pumpAndSettle();
    await ouvrirSession(tester);
  }

  testWidgets('a mid-step timer is bound to its step and cannot be started twice; the final one stays in the bottom bar only', (tester) async {
    final corps = <Map<String, Object?>>[];
    await ouvrir(
      tester,
      corps: corps,
      session: [
        etape([
          ['Faire revenir ', mesure(5, 'min'), '.'],
          ['Enfourner ', mesure(20, 'min'), '.'],
        ], pour: ['dinde'], minuteurs: [5, 20]),
      ],
    );
    expect(find.text('Minuteur 5 min'), findsOneWidget);
    expect(find.text('Minuteur 20 min'), findsNothing);
    expect(find.text('Lancer 20 min'), findsOneWidget);
    await tester.tap(find.text('Minuteur 5 min'));
    await tester.pumpAndSettle();
    expect(corps.where((c) => c.containsKey('POST /semaines/2026-W40/minuteurs')).map((c) => c.values.single), [
      {'nom': 'Dinde tomate étape 1', 'minutes': 5, 'plat': 'dinde', 'etape': 1},
    ]);
    // le minuteur tourne pour cette étape : ni puce ni « Lancer » pour en démarrer un second
    expect(find.text('Minuteur 5 min'), findsNothing);
    expect(find.text('Lancer 20 min'), findsNothing);
    // le compte à rebours se lit sous la cocotte de la recette, et en grand dans celle de l'étape
    expect(find.text('5:00'), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('one dot per step says done, shown or to do, and tapping one jumps to it', (tester) async {
    final handle = tester.ensureSemantics();
    await ouvrir(tester);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(tester.getSemantics(find.byKey(const ValueKey('etape-point-1'))).label, 'Étape 1, à faire');
    expect(tester.getSize(find.descendant(of: find.byKey(const ValueKey('etape-point-2')), matching: find.byType(InkWell))), const Size(48, 48));
    await tester.tap(find.text('Déjà fait'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Étape 2 sur 2'), findsOneWidget);
    expect(tester.getSemantics(find.byKey(const ValueKey('etape-point-1'))).label, 'Étape 1, faite');
    await tester.tap(find.byKey(const ValueKey('etape-point-1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Étape 1 sur 2'), findsOneWidget);
    // « Faite » : une coche et le mot, pas seulement une couleur
    expect(find.descendant(of: find.byType(EtapeFaite), matching: find.text('Faite')), findsOneWidget);
    expect(find.bySemanticsIdentifier('etape-defaire'), findsOneWidget);
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an ingredient marked by the server is drawn in the pot, and the step text stops growing at 150 %', (tester) async {
    final handle = tester.ensureSemantics();
    await ouvrir(
      tester,
      session: [
        etape([
          [
            'Couper le ',
            {'texte': 'poivron rouge', 'ingredient': 'poivron rouge'},
            ' en lamelles.',
          ],
        ], pour: ['dinde']),
      ],
    );
    final carte = find.byType(EtapeCuisine);
    expect(find.descendant(of: find.byType(RecetteCuisine), matching: find.byType(IngredientsDessines)), findsOneWidget);
    // le dessin est décoratif : TalkBack lit la phrase telle qu'écrite
    expect(tester.getSemantics(find.descendant(of: carte, matching: find.byType(RichText)).first).label, 'Couper le poivron rouge en lamelles.');
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpAndSettle();
    final texte = find.descendant(of: carte, matching: find.byType(RichText)).first;
    expect(MediaQuery.textScalerOf(tester.element(texte)).scale(10), 15);
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the header holds the recipe name and one labelled Ingrédients button, nothing else; no pull to refresh', (tester) async {
    await ouvrir(tester);
    final barre = find.byType(AppBar);
    expect(find.descendant(of: barre, matching: find.text('Dinde tomate')), findsOneWidget);
    expect(find.descendant(of: barre, matching: find.text('Ingrédients')), findsOneWidget);
    // le retour seul, plus d'icône d'action
    expect(find.descendant(of: barre, matching: find.byType(IconButton)), findsOneWidget);
    expect(find.descendant(of: barre, matching: find.byType(BackButton)), findsOneWidget);
    expect(find.descendant(of: barre, matching: find.byType(CocotteRecette)), findsNothing);
    expect(find.byTooltip('Toutes les étapes'), findsNothing);
    expect(find.byTooltip('Voir la recette'), findsNothing);
    expect(find.descendant(of: find.byType(CuisinePage), matching: find.byType(RefreshIndicator)), findsNothing);
    // la mise en place : chaque ingrédient avec son icône et sa quantité
    await tester.tap(find.text('Ingrédients'));
    await tester.pumpAndSettle();
    final feuille = find.byType(BottomSheet);
    expect(find.descendant(of: feuille, matching: find.byType(FoodIcon)), findsOneWidget);
    expect(find.descendant(of: feuille, matching: find.text('filet de dinde')), findsOneWidget);
    expect(find.descendant(of: feuille, matching: find.text('780 g')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
