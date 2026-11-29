import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  // tout est coché : les en-têtes visibles sont donc ceux du panier ; tomate sert deux recettes
  Map<String, Object?> semaineToutCochee() {
    final base = semaineAvecCourses();
    final rapport = base['rapport'] as Json;
    final courses = rapport['courses'] as List;
    return {
      ...base,
      'cochees': [
        for (final c in courses) {'nom': (c as Json)['nom'], 'achat': c['achat'], 'par': 'Alex', 'acheter': false, 'a_jour': true},
      ],
      'ajouts': [
        {'id': 'a1', 'nom': 'pain', 'par': 'Marie', 'coche': true},
      ],
      'rapport': {
        ...rapport,
        'courses': [
          {...courses.first as Json, 'recettes': [{'recette': 'Tofu satay', 'quantite': '80 g'}]},
          {
            ...courses.last as Json,
            'recettes': [
              {'recette': 'Tofu satay', 'quantite': '600 g'},
              {'recette': 'Dinde au riz', 'quantite': '400 g'},
            ],
          },
        ],
      },
    };
  }

  Future<void> ouvrirPanier(WidgetTester tester, String vue) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({'courses-vue': vue});
    final serveur = fakeServer([]);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient(
          (r) async => switch ('${r.method} ${r.url.path}') {
            'GET /recettes' => json([recette, satay]),
            'GET /semaines/2026-W40' => json(semaineToutCochee()),
            _ => relayer(serveur, r),
          },
        ),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dans le panier (3)'));
    await tester.pumpAndSettle();
  }

  testWidgets('by aisle, the basket groups checked items under their aisle, then the checked additions under Ajouts', (tester) async {
    await ouvrirPanier(tester, 'rayon');
    expect(find.text('Fruits et légumes'), findsOneWidget);
    expect(find.text('Épicerie du monde'), findsOneWidget);
    expect(find.text('Ajouts'), findsOneWidget);
    expect(find.text('tomate'), findsOneWidget);
    expect(find.text('pain'), findsOneWidget);
    // Ajouts passe en dernier
    expect(tester.getTopLeft(find.text('Ajouts')).dy, greaterThan(tester.getTopLeft(find.text('Épicerie du monde')).dy));
  });

  testWidgets('by recipe, a shared checked item sits under each recipe and the header counts it once', (tester) async {
    await ouvrirPanier(tester, 'recette');
    expect(find.text('Tofu satay'), findsOneWidget);
    expect(find.text('Dinde au riz'), findsOneWidget);
    expect(find.text('Ajouts'), findsOneWidget);
    expect(find.text('tomate'), findsNWidgets(2));
    expect(find.text('Dans le panier (3)'), findsOneWidget);
  });

  testWidgets('unticking from the basket still brings the item back to the list', (tester) async {
    await ouvrirPanier(tester, 'rayon');
    await tester.tap(find.widgetWithText(CheckboxListTile, 'tomate'));
    await tester.pumpAndSettle();
    expect(find.text('Dans le panier (2)'), findsOneWidget);
  });
}
