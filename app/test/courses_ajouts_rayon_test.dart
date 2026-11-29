import 'package:batch_cooking/courses/achats.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  Map<String, Object?> semaineAvecAjouts() => {
    ...semaineAvecCourses(),
    'ajouts': [
      {'id': 'a1', 'nom': 'pain', 'par': 'Marie', 'coche': false, 'rayon': null},
      {'id': 'a2', 'nom': 'Champignons de Paris 400 g', 'par': 'Marie', 'coche': false, 'rayon': 'Fruits et légumes'},
      {'id': 'a3', 'nom': 'Cornichons 1 bocal', 'par': 'Alex', 'coche': true, 'rayon': 'Épicerie'},
    ],
  };

  Future<void> ouvrirCourses(WidgetTester tester, String vue) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'courses-vue': vue});
    await ouvrirAvec(tester, semaineAvecAjouts());
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
  }

  testWidgets('by aisle, an addition with an aisle sits in that aisle, one without stays loose, a ticked one goes to the basket under its aisle', (tester) async {
    await ouvrirCourses(tester, 'rayon');
    double haut(String t) => tester.getTopLeft(find.text(t)).dy;
    final rayon = haut('Fruits et légumes');
    expect(haut('Champignons de Paris 400 g'), greaterThan(rayon));
    expect(haut('Champignons de Paris 400 g'), lessThan(haut('Épicerie du monde')));
    expect(haut('pain'), lessThan(rayon));
    expect(find.text('Dans le panier (1)'), findsOneWidget);

    await tester.tap(find.text('Dans le panier (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Épicerie'), findsOneWidget);
    expect(find.text('Cornichons 1 bocal'), findsOneWidget);
    expect(find.text('Ajouts'), findsNothing);
    expect(find.text('1 sur 5'), findsOneWidget);
  });

  testWidgets('by recipe, additions stay in their own block, ticked ones under Ajouts', (tester) async {
    await ouvrirCourses(tester, 'recette');
    expect(find.text('Champignons de Paris 400 g'), findsOneWidget);
    expect(find.text('pain'), findsOneWidget);
    await tester.tap(find.text('Dans le panier (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Ajouts'), findsOneWidget);
  });

  test('the shared list files an addition under its aisle, or Perso without one', () {
    final texte = listeAPartager(
      [
        {'nom': 'tomate', 'rayon': 'Fruits et légumes', 'achat': '1 kg'},
      ],
      const [],
      [
        {'nom': 'Champignons de Paris 400 g', 'rayon': 'Fruits et légumes'},
        {'nom': 'pain', 'rayon': null},
      ],
    );
    expect(texte, 'Fruits et légumes\n- tomate (1 kg)\n- Champignons de Paris 400 g\n\nPerso\n- pain');
  });
}
