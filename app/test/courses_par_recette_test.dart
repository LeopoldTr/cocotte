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

  // tomate sert à deux recettes (600 g + 400 g, soit l'agrégat « 1 kg » du rayon) ; tahini n'en sert qu'une
  Map<String, Object?> semaineAvecCoursesParRecette() {
    final base = semaineAvecCourses();
    final rapport = base['rapport'] as Json;
    return {
      ...base,
      'rapport': {
        ...rapport,
        'courses': [
          {...(rapport['courses'] as List).first as Json, 'recettes': [{'recette': 'Tofu satay', 'quantite': '80 g'}]},
          {
            ...(rapport['courses'] as List).last as Json,
            'recettes': [
              {'recette': 'Tofu satay', 'quantite': '600 g'},
              {'recette': 'Dinde au riz', 'quantite': '400 g'},
            ],
          },
        ],
      },
    };
  }

  testWidgets('switching to the per-recipe view lists a shared article under each recipe, in its own quantity, with a shared tick', (tester) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
    final serveur = fakeServer([]);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient(
          (r) async => switch ('${r.method} ${r.url.path}') {
            'GET /recettes' => json([recette, satay]),
            'PUT /semaines/2026-W40/courses/tomate' => json({'nom': 'tomate', 'coche': true, 'achat': '1 kg', 'acheter': false, 'par': 'Alex'}),
            'GET /semaines/2026-W40' => json(semaineAvecCoursesParRecette()),
            _ => relayer(serveur, r),
          },
        ),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
    // par défaut, la vue par rayon, avec la quantité agrégée
    expect(find.text('Fruits et légumes'), findsOneWidget);
    expect(find.text('tomate'), findsOneWidget);

    await tester.tap(find.bySemanticsIdentifier('vue-recette'));
    await tester.pumpAndSettle();
    expect(find.text('Fruits et légumes'), findsNothing);
    expect(find.text('Tofu satay'), findsOneWidget);
    expect(find.text('Dinde au riz'), findsOneWidget);
    // tomate apparaît sous chaque recette, avec sa propre quantité
    expect(find.text('tomate'), findsNWidgets(2));
    // sa propre quantité, sans coût à côté (achat par conditionnement, un prorata par recette serait trompeur)
    expect(find.text('600 g'), findsOneWidget);
    expect(find.text('400 g'), findsOneWidget);

    // cocher l'une des deux fait partir les deux occurrences au même panier (même article, même état serveur)
    await tester.tap(ligneDe('tomate').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('1 sur 2 dans le panier'), findsOneWidget);
    // tomate reste sous chaque recette, parmi ce qui est déjà pris
    await ouvrirPris(tester, 'Tofu satay');
    await ouvrirPris(tester, 'Dinde au riz');
    expect(ligneDe('tomate'), findsNWidgets(2));
    expect(estCoche(tester, 'tomate'), isTrue);

    // la vue choisie est mémorisée
    expect((await SharedPreferences.getInstance()).getString('courses-vue'), 'recette');
    await tester.tap(find.bySemanticsIdentifier('vue-rayon'));
    await tester.pumpAndSettle();
    // tomate est prise : son rayon garde sa place et le dit
    expect(find.text('Fruits et légumes'), findsOneWidget);
    expect(find.text('1 déjà pris'), findsOneWidget);
  });
}
