import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/recettes/filtres.dart';
import 'package:batch_cooking/recettes/recherche.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures/etapes.dart';

Map<String, Object?> plat(
  String nom, {
  String cuisine = 'levantine',
  num prix = 2,
  int min = 30,
  bool vegetarien = false,
  bool vegetalien = false,
  bool sansPorc = true,
  bool faite = false,
  bool aimee = false,
}) => {
  'id': nom,
  'nom': nom,
  'cuisine': cuisine,
  'cout_portion': prix,
  'etapes': [
    etape([
      ['cuire'],
    ], min: min),
  ],
  'etiquettes': {'vegetarien': vegetarien, 'vegetalien': vegetalien, 'sans_porc': sansPorc},
  'deja_cuisinee': faite,
  'notes': aimee
      ? [
          {'membre': 'Alex', 'semaine': '2026-W40', 'note': 'top', 'retour': ''},
        ]
      : [],
};

void main() {
  bool garde(Filtres f, Map<String, Object?> r) => f.garde(r);

  test('no filter keeps every recipe', () {
    expect(garde(Filtres(), plat('a')), isTrue);
    expect(Filtres().puces, isEmpty);
  });

  test('price keeps recipes at or under the cap per portion', () {
    final f = Filtres()..prixMax = 3;
    expect(garde(f, plat('a', prix: 3)), isTrue);
    expect(garde(f, plat('b', prix: 3.01)), isFalse);
    expect(f.puces.single.label, '3 € la portion au plus');
  });

  test('time sums the steps against the cap', () {
    final f = Filtres()..minutesMax = 60;
    expect(garde(f, plat('a', min: 60)), isTrue);
    expect(garde(f, plat('b', min: 61)), isFalse);
    expect(f.puces.single.label, '1 h au plus');
  });

  test('countries keep any of the chosen cuisines', () {
    final f = Filtres()..pays = {'turque', 'levantine'};
    expect(garde(f, plat('a', cuisine: 'turque')), isTrue);
    expect(garde(f, plat('b', cuisine: 'thaïlandaise')), isFalse);
    expect(f.puces.map((p) => p.label), ['levantine', 'turque']);
  });

  test('diets must all hold, a vegan recipe counts as vegetarian', () {
    final vege = Filtres()..regimes = {Regime.vegetarien};
    expect(garde(vege, plat('a', vegetalien: true)), isTrue);
    expect(garde(vege, plat('b')), isFalse);
    final vegan = Filtres()..regimes = {Regime.vegetalien};
    expect(garde(vegan, plat('c', vegetarien: true)), isFalse);
    final deux = Filtres()..regimes = {Regime.vegetarien, Regime.sansPorc};
    expect(garde(deux, plat('d', vegetarien: true, sansPorc: false)), isFalse);
    expect(garde(deux, plat('e', vegetarien: true)), isTrue);
  });

  test('already cooked keeps either side, or both', () {
    final oui = Filtres()..dejaFaite = DejaFaite.oui;
    final non = Filtres()..dejaFaite = DejaFaite.non;
    expect([garde(oui, plat('a', faite: true)), garde(oui, plat('b'))], [true, false]);
    expect([garde(non, plat('a', faite: true)), garde(non, plat('b'))], [false, true]);
    expect(non.puces.single.label, 'jamais cuisinés');
  });

  test('liked keeps the recipes the household liked', () {
    final f = Filtres()..aimees = true;
    expect(garde(f, plat('a', aimee: true)), isTrue);
    expect(garde(f, plat('b')), isFalse);
  });

  test('removing a chip clears only its filter, on a copy', () {
    final f = Filtres()
      ..aimees = true
      ..prixMax = 2;
    final copie = f.copie()..puces.firstWhere((p) => p.cle == 'prix').retirer();
    expect([copie.prixMax, copie.aimees], [0, true]);
    expect(f.prixMax, 2);
  });

  group('the sheet', () {
    final recettes = [
      plat('Dinde', prix: 2.4),
      plat('Satay', cuisine: 'thaïlandaise', prix: 1.8, vegetalien: true, faite: true),
      plat('Tajine', prix: 4.5, min: 90),
    ];

    Future<Filtres Function()> ouvrir(WidgetTester tester) async {
      var f = Filtres();
      await tester.pumpWidget(
        MaterialApp(
          home: AppScope(
            state: AppState(Api(), espace: 'e', onLogout: () {}, today: DateTime(2026, 9, 26)),
            child: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => Column(
                  children: [
                    BoutonFiltres(f, recettes: recettes, cuisines: const ['levantine', 'thaïlandaise'], onChange: (n) => setState(() => f = n)),
                    FiltresActifs(f, onChange: (n) => setState(() => f = n)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      return () => f;
    }

    testWidgets('counts live, applies on Voir, and shows each active filter as a removable word', (tester) async {
      final filtres = await ouvrir(tester);
      await tester.tap(find.text('Filtres'));
      await tester.pumpAndSettle();
      expect(find.text('Voir 3 recettes'), findsOneWidget);

      await tester.tap(find.text('3 €'));
      await tester.pumpAndSettle();
      expect(find.text('Voir 2 recettes'), findsOneWidget);
      await tester.tap(find.text('végétarien'));
      await tester.pumpAndSettle();
      expect(find.text('Voir 1 recette'), findsOneWidget);
      // rien n'est appliqué tant qu'on n'a pas validé
      expect(filtres().prixMax, 0);

      await tester.tap(find.text('Voir 1 recette'));
      await tester.pumpAndSettle();
      expect([filtres().prixMax, filtres().regimes], [3, {Regime.vegetarien}]);
      expect(find.text('3 € la portion au plus'), findsOneWidget);
      expect(find.text('végétarien'), findsOneWidget);

      await tester.tap(find.text('végétarien'));
      await tester.pumpAndSettle();
      expect(filtres().regimes, isEmpty);
      expect(find.text('végétarien'), findsNothing);
    });

    testWidgets('Tout effacer clears the draft, a filter set with no match cannot be applied', (tester) async {
      final filtres = await ouvrir(tester);
      await tester.tap(find.text('Filtres'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2 €'));
      await tester.tap(find.textContaining('30'));
      await tester.pumpAndSettle();
      expect(find.text('Voir 1 recette'), findsOneWidget);
      await tester.tap(find.text('oui'));
      await tester.pumpAndSettle();
      expect(find.text('Voir 1 recette'), findsOneWidget);
      await tester.tap(find.text('non'));
      await tester.pumpAndSettle();
      expect(find.text('Aucune recette'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Aucune recette')).onPressed, isNull);

      await tester.tap(find.text('Tout effacer'));
      await tester.pumpAndSettle();
      expect(find.text('Voir 3 recettes'), findsOneWidget);
      await tester.tap(find.text('Voir 3 recettes'));
      await tester.pumpAndSettle();
      expect(filtres().puces, isEmpty);
    });

    testWidgets('meets the tap target and labelling guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      await ouvrir(tester);
      await tester.tap(find.text('Filtres'));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });
}
