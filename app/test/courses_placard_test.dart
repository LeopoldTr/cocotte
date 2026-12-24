import 'package:batch_cooking/core/barre.dart';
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

  // reproduit le bug remonté : tomate cochée, cumin marqué « à acheter » mais sans ligne à cocher dans la liste
  Map<String, Object?> semaineAvecPlacardACocher() => {
    ...semaineAvecCourses(),
    'cochees': [
      {'nom': 'tomate', 'achat': '1 kg', 'par': 'Marie', 'acheter': false, 'a_jour': true},
    ],
    'rapport': {
      'paid': 3.2,
      'courses': [
        {'nom': 'tomate', 'rayon': 'Fruits et légumes', 'besoin': '1 kg', 'achat': '1 kg', 'surplus': false, 'cout': 3.2, 'verifier': <String>[]},
      ],
      'placard': [
        {'nom': 'cumin', 'rayon': 'Épices', 'quantite': '9 g', 'achat': '9 g', 'cout': 0.36, 'acheter': true, 'verifier': <String>[]},
      ],
      'repartition': <Object>[],
    },
  };

  testWidgets('a cupboard item marked à acheter is a normal tickable line, and ticking it empties the counter and the tab badge', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
    final serveur = fakeServer([]);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient(
          (r) async => switch ('${r.method} ${r.url.path}') {
            'GET /recettes' => json([recette, satay]),
            'GET /semaines/2026-W40' => json(semaineAvecPlacardACocher()),
            'PUT /semaines/2026-W40/courses/cumin' => json({'nom': 'cumin', 'coche': true, 'achat': '9 g', 'acheter': true, 'par': 'Alex'}),
            _ => relayer(serveur, r),
          },
        ),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
    expect(tester.widget<BarreOnglets>(find.byType(BarreOnglets)).restants, 1);
    expect(find.text('1 article à acheter · 0,36 €'), findsOneWidget);
    expect(find.text('1 sur 2'), findsOneWidget);
    expect(find.text('Placard : vérifie que tu en as'), findsNothing);
    final ligneCumin = find.widgetWithText(ListTile, 'cumin');
    expect(ligneCumin, findsOneWidget);
    expect(find.descendant(of: ligneCumin, matching: find.text('Placard')), findsOneWidget);

    // taper la ligne (hors de la case et de l'action) la coche, comme une course normale
    await tester.tap(find.text('cumin'));
    await tester.pumpAndSettle();

    expect(find.text('Tout est acheté'), findsOneWidget);
    expect(find.text('2 sur 2'), findsOneWidget);
    expect(tester.widget<BarreOnglets>(find.byType(BarreOnglets)).restants, 0);
  });

  testWidgets('the « J\'en ai déjà » action puts a cupboard line back without ticking it', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
    final serveur = fakeServer([]);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient(
          (r) async => switch ('${r.method} ${r.url.path}') {
            'GET /recettes' => json([recette, satay]),
            'GET /semaines/2026-W40' => json(semaineAvecPlacardACocher()),
            'PUT /semaines/2026-W40/courses/cumin' => json({'nom': 'cumin', 'coche': false, 'achat': '9 g', 'acheter': false, 'par': null}),
            _ => relayer(serveur, r),
          },
        ),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('J\'en ai déjà, retirer de la liste'));
    await tester.pumpAndSettle();

    // partie du besoin, pas du panier : elle n'a jamais été cochée, elle revient dans la carte Placard
    expect(find.widgetWithText(ListTile, 'cumin'), findsNothing);
    expect(find.text('Tout est acheté'), findsOneWidget);
    await tester.tap(find.text('Dans le panier (1)'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(CheckboxListTile, 'cumin'), findsNothing);
    await tester.tap(find.text('Placard : vérifie que tu en as'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.widgetWithText(SwitchListTile, 'cumin'), matching: find.text('J\'en ai')), findsOneWidget);
  });
}
