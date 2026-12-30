import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/courses.dart';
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
    SharedPreferences.setMockInitialValues({'langue': 'en'});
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

  testWidgets('an app set to English reads the grocery list in English, with shared ticks and changed amounts', (tester) async {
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
    expect(find.text('2 items\nto go'), findsOneWidget);
    expect(find.text('about €3.50, 1 of 3 in the basket'), findsOneWidget);
    expect(find.byTooltip('Share the list'), findsOneWidget);
    expect(find.text('by aisle'), findsWidgets);
    expect(find.text('by recipe'), findsWidgets);
    expect(find.textContaining('Household allergies:'), findsOneWidget);
    expect(find.textContaining('Read the label on flagged products'), findsOneWidget);
    expect(find.text('changed since you checked it off'), findsOneWidget);
    expect(find.byTooltip('Add to the list'), findsOneWidget);
    expect(find.text('Added by Marie'), findsOneWidget);
    expect(find.byTooltip('Remove pain'), findsOneWidget);
    expect(find.text('In your pantry?'), findsOneWidget);
    expect(find.textContaining('il en faut'), findsNothing);
    expect(find.textContaining('need 80 g'), findsOneWidget);
    expect(find.text('1 in the basket'), findsOneWidget);
    await ouvrirPris(tester, 'Fruits et légumes');
    expect(find.text('Checked by Marie'), findsOneWidget);
    await tester.tap(find.bySemanticsIdentifier('placard'));
    await tester.pumpAndSettle();
    expect(find.text('Tap what you\'re missing: it joins the list.'), findsOneWidget);
  });

  testWidgets('an app set to English is asked for the grocery total in English once everything is bought', (tester) async {
    await ouvrirCoursesEn(tester, {
      ...semaineAvecCourses(),
      'cochees': [
        {'nom': 'tomate', 'achat': '1 kg', 'par': 'Alex', 'acheter': false, 'a_jour': true},
        {'nom': 'tahini', 'achat': '1 pot', 'par': 'Alex', 'acheter': false, 'a_jour': true},
      ],
    });
    expect(find.text("It's all\nin the basket"), findsOneWidget);
    expect(find.textContaining('Log what you spent to track your €'), findsOneWidget);
    await tester.tap(find.text('Log'));
    await tester.pumpAndSettle();
    expect(find.text('How much did you spend?'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
  });
}
