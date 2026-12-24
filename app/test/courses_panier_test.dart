import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/courses.dart';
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
  }

  testWidgets('by aisle, what is taken stays under its aisle, and the checked additions without one come last', (tester) async {
    await ouvrirPanier(tester, 'rayon');
    expect(find.text('Fruits et légumes'), findsOneWidget);
    expect(find.text('Épicerie du monde'), findsOneWidget);
    expect(find.text('1 déjà pris'), findsNWidgets(3));
    expect(find.text('tomate'), findsNothing);
    await ouvrirPris(tester, 'Fruits et légumes');
    await ouvrirPris(tester, 'Et aussi');
    expect(find.text('tomate'), findsOneWidget);
    expect(find.text('pain'), findsOneWidget);
    // ce qui n'a pas de rayon passe en dernier
    expect(tester.getTopLeft(find.text('Et aussi')).dy, greaterThan(tester.getTopLeft(find.text('Épicerie du monde')).dy));
  });

  testWidgets('by recipe, a shared checked item sits under each recipe and is counted once', (tester) async {
    await ouvrirPanier(tester, 'recette');
    expect(find.text('Tofu satay'), findsOneWidget);
    expect(find.text('Dinde au riz'), findsOneWidget);
    expect(find.text('Et aussi'), findsOneWidget);
    await ouvrirPris(tester, 'Tofu satay');
    await ouvrirPris(tester, 'Dinde au riz');
    expect(find.text('tomate'), findsNWidgets(2));
    await tester.tap(find.text('tomate').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('2 sur 3 dans le panier'), findsOneWidget);
  });

  testWidgets('unticking from the basket still brings the item back to the list', (tester) async {
    await ouvrirPanier(tester, 'rayon');
    await ouvrirPris(tester, 'Fruits et légumes');
    await tester.tap(ligneDe('tomate'));
    await tester.pumpAndSettle();
    expect(find.text('Encore\n1 article'), findsOneWidget);
    expect(estCoche(tester, 'tomate'), isFalse);
  });
}
