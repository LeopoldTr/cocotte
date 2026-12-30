
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/recettes/doses.dart';
import 'package:batch_cooking/recettes/recette_detail.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

const _rappel = 'Le contrôle aide, mais ne voit pas tout : lis toujours la recette et l\'étiquette, des traces sont possibles.';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('a recipe page lists its allergens, or says it has none of the 14, next to its diet labels', (tester) async {
    await ouvrirAvec(tester, semaineAvecAlertes());
    await ouvrirFiche(tester, 'Tofu satay');
    expect(find.text('Allergènes'), findsOneWidget);
    expect(find.text('arachides, soja, fruits à coque. $_rappel'), findsOneWidget);
    expect(find.text('Vegan, Piquant'), findsOneWidget);
    // le régime le plus strict dit le reste
    expect(find.text('Végétarien'), findsNothing);
    expect(find.text('Sans porc'), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await ouvrirFiche(tester, 'Dinde tomate');
    expect(find.text('Aucun des 14 allergènes réglementaires repéré. $_rappel'), findsOneWidget);
    expect(find.text('Sans porc'), findsOneWidget);
    expect(find.textContaining('Vegan'), findsNothing);
  });

  test('a recipe with learned ingredients of unknown allergens never claims to have none', () {
    expect(phraseAllergenes(['lait'], [], reglementaires: 14), 'lait. $_rappel');
    expect(phraseAllergenes([], [], reglementaires: 14), 'Aucun des 14 allergènes réglementaires repéré. $_rappel');
    expect(phraseAllergenes([], ['piment oiseau'], reglementaires: 14), 'Inconnus pour piment oiseau : vérifie l\'étiquette. $_rappel');
    expect(phraseAllergenes(['gluten'], ['piment oiseau', 'sauce xo'], reglementaires: 14), 'gluten ; inconnus pour piment oiseau, sauce xo : vérifie l\'étiquette. $_rappel');
  });

  testWidgets('the recipe page opened from the selection stays in sync with its chosen portions', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    await ouvrirAvec(tester, semaineAvecAlertes());
    await ouvrirFiche(tester, 'Dinde tomate');
    expect(find.bySemanticsLabel('Dans ma semaine : 4 portions'), findsOneWidget);
    await tester.tap(find.byTooltip('Ajouter des portions : Dinde tomate'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Dans ma semaine : 6 portions'), findsOneWidget);
    await tester.tap(find.text('Retirer'));
    await tester.pumpAndSettle();
    // retirée : les doses affichées restent, et l'ajout revient
    expect(find.bySemanticsLabel('Afficher pour 6 portions'), findsOneWidget);
    expect(find.text('Ajouter'), findsOneWidget);
  });

  testWidgets('the household can write and edit a memo on a recipe, kept across reopenings', (tester) async {
    await ouvrirAvec(tester, semaineAvecAlertes());
    await ouvrirFiche(tester, 'Dinde tomate');
    // le mémo vit dans l'en-tête, visible sous l'onglet par défaut (Ingrédients)
    expect(find.text('Moins de sel'), findsNothing);
    await tester.tap(find.text('Ajouter un mémo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Moins de sel');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Moins de sel'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await ouvrirFiche(tester, 'Dinde tomate');
    expect(find.text('Moins de sel'), findsOneWidget);
    expect(find.byTooltip('Modifier le mémo'), findsOneWidget);
  });

  testWidgets('leaving the memo editor with an unsaved change asks for confirmation, an untouched one does not', (tester) async {
    await ouvrirAvec(tester, semaineAvecAlertes());
    await ouvrirFiche(tester, 'Dinde tomate');

    // rien tapé : le retour arrière ferme sans rien demander
    await tester.tap(find.text('Ajouter un mémo'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Un mot sur ce plat\u00a0?'), findsNothing);

    // une saisie non enregistrée : le retour arrière prévient, « Continuer la saisie » garde le texte
    await tester.tap(find.text('Ajouter un mémo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Moins de sel');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Abandonner le mémo en cours\u00a0?'), findsOneWidget);
    await tester.tap(find.text('Continuer la saisie'));
    await tester.pumpAndSettle();
    expect(find.text('Moins de sel'), findsOneWidget);

    // « Abandonner » ferme sans enregistrer
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abandonner'));
    await tester.pumpAndSettle();
    expect(find.text('Un mot sur ce plat\u00a0?'), findsNothing);
    expect(find.text('Ajouter un mémo'), findsOneWidget);
  });

  testWidgets('a horizontal swipe on the tab content switches between ingredients, steps and nutrition', (tester) async {
    await ouvrirAvec(tester, semaineAvecAlertes());
    await ouvrirFiche(tester, 'Dinde tomate');
    final controleur = DefaultTabController.of(tester.element(find.byType(TabBarView)));
    expect(controleur.index, 0);
    await tester.fling(find.byType(TabBarView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(controleur.index, 1);
    await tester.fling(find.byType(TabBarView), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(controleur.index, 0);
  });

  testWidgets('a long recipe name wraps in full in the header, truncated only in the compact app bar', (tester) async {
    await ouvrirAvec(tester, semaineAvecAlertes());
    final s = AppScope.of(tester.element(find.text('Toutes nos recettes')));
    const long = 'Gratin de semoule forestière aux champignons et lardons fumés, sauce béchamel maison';
    s.recettes.firstWhere((r) => r['id'] == 'r1')['nom'] = long;
    await tester.pumpWidget(MaterialApp(home: AppScope(state: s, child: const RecetteDetail('r1'))));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(AppBar), matching: find.text(long)), findsNothing);
    final titreEnTete = tester.widget<Text>(find.descendant(of: find.byType(Semantics), matching: find.text(long)).first);
    expect(titreEnTete.maxLines, isNull);
    // la barre du haut prend le relais une fois le grand nom passé
    await tester.drag(find.byType(TabBarView), const Offset(0, -900));
    await tester.pumpAndSettle();
    final styleBarre = DefaultTextStyle.of(tester.element(find.descendant(of: find.byType(AppBar), matching: find.text(long))));
    expect(styleBarre.overflow, TextOverflow.ellipsis);
    expect(styleBarre.softWrap, isFalse);
  });

  testWidgets('the recipe page shows the name as is and its description below, never cut from the name', (tester) async {
    await ouvrirAvec(tester, semaineAvecAlertes());
    final s = AppScope.of(tester.element(find.text('Toutes nos recettes')));
    final r = s.recettes.firstWhere((r) => r['id'] == 'r1');
    r['nom'] = 'Curry (maison)';
    r['description'] = 'Riz basmati, coriandre et citron vert';
    await tester.pumpWidget(MaterialApp(home: AppScope(state: s, child: const RecetteDetail('r1'))));
    await tester.pumpAndSettle();
    expect(find.text('Curry (maison)'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Riz basmati, coriandre et citron vert')).maxLines, 1);
    expect(find.text('maison'), findsNothing);

    r['description'] = '';
    await tester.pumpWidget(MaterialApp(home: AppScope(state: s, child: const RecetteDetail('r1', key: ValueKey('sans')))));
    await tester.pumpAndSettle();
    expect(find.text('Riz basmati, coriandre et citron vert'), findsNothing);
  });

  testWidgets('the ingredients/steps/nutrition tab bar stays in the initial viewport on a small phone (360×640)', (tester) async {
    await ouvrirAvec(tester, semaineAvecAlertes());
    // la fiche seule, sans barre de sélection (comme ouverte depuis Cuisine) : seul l'en-tête de la
    // fiche doit tenir à 360 dp, pas le reste de l'app ni la barre liée à la sélection hebdomadaire
    final s = AppScope.of(tester.element(find.text('Toutes nos recettes')));
    s.recettes.firstWhere((r) => r['id'] == 'r1')['description'] = 'Une description assez longue pour remplir toute la ligne sous le titre de la fiche';
    // devicePixelRatio par défaut (3) : en pixels physiques, 360×640 dp logiques
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // remplace tout l'arbre : la coquille de l'app (home.dart) ne vise pas 360 dp, seule la fiche nous intéresse ici
    await tester.pumpWidget(MaterialApp(home: AppScope(state: s, child: const RecetteDetail('r1'))));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(TabBar)).bottom, lessThanOrEqualTo(640));
  });

  testWidgets('the recipe page gives the carbon footprint, its comparison and the out-of-season produce', (tester) async {
    await ouvrirAvec(tester, semaineAvecAlertes());
    final s = AppScope.of(tester.element(find.text('Toutes nos recettes')));
    s.recettes.removeWhere((r) => r['id'] == 'r1');
    s.recettes.add({...recette, 'co2_portion': 2.4, 'co2_niveau': 'eleve', 'sans_co2': ['sel'], 'hors_saison': ['asperge verte']});
    await tester.pumpWidget(MaterialApp(home: AppScope(state: s, child: const RecetteDetail('r1'))));
    await tester.pumpAndSettle();
    expect(find.text('Hors saison : asperge verte'), findsOneWidget);
    await tester.ensureVisible(find.text('Nutrition'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nutrition'));
    await tester.pumpAndSettle();
    expect(find.text('≈ 2,4 kg CO2e/portion au minimum (élevé)'), findsOneWidget);
    expect(find.text('Pas de saison en ce moment : asperge verte.'), findsOneWidget);
    expect(find.textContaining('leur empreinte réelle est plus élevée'), findsOneWidget);
  });
}
