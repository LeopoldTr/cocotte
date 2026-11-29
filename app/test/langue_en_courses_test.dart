import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });
  // la langue retenue vit dans Intl.defaultLocale : on la rend au français pour la suite
  tearDown(() => Intl.defaultLocale = null);

  Future<void> ouvrirCoursesEn(WidgetTester tester, Map<String, Object?> semaine) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    final serveur = fakeServer([]);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient(
          (r) async => switch ('${r.method} ${r.url.path}') {
            'GET /recettes' => json([recette, satay]),
            'GET /semaines/2026-W40' => json(semaine),
            _ => relayer(serveur, r),
          },
        ),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Groceries').last);
    await tester.pumpAndSettle();
  }

  testWidgets('an English phone reads the grocery list in English, with shared ticks and changed amounts', (tester) async {
    await ouvrirCoursesEn(tester, {
      ...semaineAvecCourses(),
      'cochees': [
        {'nom': 'tomate', 'achat': '1 kg', 'par': 'Marie', 'acheter': false, 'a_jour': true},
        {'nom': 'tahini', 'achat': '2 pots', 'par': 'Alex', 'acheter': false, 'a_jour': false},
      ],
      'ajouts': [
        {'id': 'a1', 'nom': 'pain', 'par': 'Marie', 'coche': false},
      ],
    });
    expect(find.text('2 items to buy · €3.50'), findsOneWidget);
    expect(find.byTooltip('Share the list'), findsOneWidget);
    expect(find.text('By aisle'), findsOneWidget);
    expect(find.text('By recipe'), findsOneWidget);
    expect(find.text('1 of 3'), findsOneWidget);
    expect(find.textContaining('Household allergies:'), findsOneWidget);
    expect(find.text('Check the label'), findsOneWidget);
    expect(find.text('-1 pot since the change'), findsOneWidget);
    expect(find.text('Add an item'), findsOneWidget);
    expect(find.byTooltip('Add the item'), findsOneWidget);
    expect(find.text('Added by Marie'), findsOneWidget);
    expect(find.byTooltip('Remove pain'), findsOneWidget);
    expect(find.text('Pantry: check that you have it'), findsOneWidget);
    expect(find.textContaining('il en faut'), findsNothing);
    expect(find.textContaining('need 80 g'), findsOneWidget);
    expect(find.text('In the basket (1)'), findsOneWidget);
    await tester.tap(find.text('In the basket (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Checked by Marie'), findsOneWidget);
    await tester.tap(find.text('Pantry: check that you have it'));
    await tester.pumpAndSettle();
    expect(find.text('I have it'), findsWidgets);
  });

  testWidgets('an English phone is asked for the grocery total in English once everything is bought', (tester) async {
    await ouvrirCoursesEn(tester, {
      ...semaineAvecCourses(),
      'cochees': [
        {'nom': 'tomate', 'achat': '1 kg', 'par': 'Alex', 'acheter': false, 'a_jour': true},
        {'nom': 'tahini', 'achat': '1 pot', 'par': 'Alex', 'acheter': false, 'a_jour': true},
      ],
    });
    expect(find.text("Everything's bought"), findsOneWidget);
    expect(find.textContaining('Log what you spent to track your €'), findsOneWidget);
    await tester.tap(find.text('Log'));
    await tester.pumpAndSettle();
    expect(find.text('How much did you spend?'), findsOneWidget);
    expect(find.text('Shopping total'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
  });
}
