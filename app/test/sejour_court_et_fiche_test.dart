// Un court séjour a son budget et sa question ; un plat interdit ne se propose pas ; la consigne du soir se lit en entier.
import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/main.dart';
import 'package:batch_cooking/recettes/recette_widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/plan.dart';
import 'fixtures/sejours.dart';
import 'fixtures/serveur.dart';
import 'fixtures/table.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  RepasDate le(int jour, String moment) => (jour: DateTime(2026, 10, jour), moment: moment);

  test('a trip that fits in one plan has a budget for its own meals, a longer one a weekly budget', () {
    expect(Sejour(le(7, 'soir'), le(9, 'midi')).repasDuBudget, 4);
    expect(Sejour(le(7, 'midi'), le(13, 'soir')).repasDuBudget, 14);
    expect(Sejour(le(7, 'soir'), le(14, 'midi')).repasDuBudget, isNull);
  });

  test('the session day is only named until it has passed', () {
    String? jour(DateTime quand) => AppState(Api(), espace: 'e', onLogout: () {}, today: quand).jourDeSession({'semaine': '2026-W41', 'debut_plan': '2026-10-07'});
    expect(jour(DateTime(2026, 10, 6, 23)), 'mardi');
    expect(jour(DateTime(2026, 10, 7, 8)), isNull);
  });

  test('aisles read in the language of the phone, and an unknown title stays as it is', () {
    final r = Referentiel(const {'rayons_noms': [{'cle': 'Boucherie', 'libelle': 'Butcher'}]});
    expect([r.rayon('Boucherie'), r.rayon('Perso')], ['Butcher', 'Perso']);
  });

  test('a short trip shows and sets the budget of its meals, the API keeps the one of a full week', () {
    final s = AppState(Api(), espace: 'e', onLogout: () {}, today: DateTime(2026, 9, 30))..me = chaletMoi();
    (s.me!['foyer'] as Map)['reglages'] = {'budget_max': 140};
    expect(s.budget, 40);
    (s.me!['foyer'] as Map)['sejour'] = null;
    expect(s.budget, 140);
  });

  testWidgets('the household of a short trip shows the budget of the trip', (tester) async {
    tester.view.physicalSize = const Size(1200, 7000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues(maisonEtChalet(actif: 'e2'));
    await tester.pumpWidget(BatchApp(client: serveurSejours(), today: DateTime(2026, 9, 30, 18)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('onglet-foyer')));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^pour le séjour, \d+ portions$')), findsOneWidget);
    expect(find.textContaining('par semaine, pour'), findsNothing);
  });

  Future<void> fiche(WidgetTester tester, String repere) async {
    tester.view.physicalSize = const Size(1200, 5000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(BatchApp(client: serveurTable(), today: DateTime(2026, 9, 26, 19, 22)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('onglet-recettes')));
    await tester.pumpAndSettle();
    final bande = find.byKey(ValueKey('bibliotheque-$repere'));
    await tester.ensureVisible(bande);
    await tester.tap(bande);
    await tester.pumpAndSettle();
  }

  testWidgets('a dish someone is allergic to offers another one, its allergen first', (tester) async {
    await fiche(tester, 'nouilles-sautées-aux-cacahuètes');
    expect(tester.widgetList<LigneIngredient>(find.byType(LigneIngredient)).first.l['nom'], 'cacahuètes');
    expect(find.bySemanticsIdentifier('portions'), findsNothing);
    await tester.tap(find.text('Voir un autre plat'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bibliotheque-nouilles-sautées-aux-cacahuètes')), findsOneWidget);
    await accessible(tester);
  });

  testWidgets('a dish everybody can eat keeps its portions', (tester) async {
    await fiche(tester, 'dahl-de-lentilles-corail');
    expect(find.text('Voir un autre plat'), findsNothing);
    expect(find.bySemanticsIdentifier('portions'), findsOneWidget);
  });

  testWidgets('the instruction of tonight is never cut', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    final longue = 'Réchauffer dix minutes à feu doux en remuant, ajouter les épinards et le jus de citron, puis servir avec le riz ${'bien chaud ' * 12}'.trim();
    final semaine = semainePleine();
    for (final p in ((semaine['menu']! as Map)['plats'] as List).cast<Map>()) {
      p['jour_j'] = longue;
    }
    await tester.pumpWidget(BatchApp(client: serveurPlan(semaine), today: DateTime(2026, 9, 29, 18, 40)));
    await tester.pumpAndSettle();
    final texte = tester.widget<Text>(find.text(longue));
    expect([texte.maxLines, texte.overflow], [null, null]);
    expect(tester.takeException(), isNull);
  });
}
