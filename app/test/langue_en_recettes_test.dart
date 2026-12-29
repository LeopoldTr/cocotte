import 'dart:convert';
import 'dart:io';

import 'package:batch_cooking/core/icones.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });
  // la langue retenue vit dans Intl.defaultLocale : on la rend au français pour la suite
  tearDown(() => Intl.defaultLocale = null);

  Future<void> ouvrirRecettesEn(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'langue': 'en'});
    await ouvrirAvec(tester, semaineAvecAlertes());
    await tester.tap(find.text('Recipes').first);
    await tester.pumpAndSettle();
  }

  testWidgets('an app set to English gets the English Recipes tab, with its filters', (tester) async {
    await ouvrirRecettesEn(tester);
    expect(find.widgetWithText(TextField, 'Name of a dish'), findsOneWidget);
    expect(find.text('Filters'), findsOneWidget);
    expect(find.text('Discover recipes'), findsOneWidget);
    expect(find.text('Dinde tomate'), findsOneWidget);
    expect(find.textContaining('€2.44 a portion'), findsWidgets);
    expect(find.text('4 portions picked'), findsWidgets);

    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    expect(find.text('A portion costs at most'), findsOneWidget);
    expect(find.text('Ready in'), findsOneWidget);
    expect(find.text('Already cooked here'), findsOneWidget);
    expect(find.text('Diet'), findsOneWidget);
    expect(find.text('only the liked ones'), findsOneWidget);
    expect(find.text('Clear all'), findsOneWidget);
    expect(find.text('See 2 recipes'), findsOneWidget);
    await tester.tap(find.text('vegetarian'));
    await tester.pumpAndSettle();
    expect(find.text('See 1 recipe'), findsOneWidget);
    await tester.tap(find.text('See 1 recipe'));
    await tester.pumpAndSettle();
    expect(find.text('Dinde tomate'), findsNothing);
    expect(find.text('Tofu satay'), findsOneWidget);
    expect(find.text('vegetarian'), findsOneWidget);
  });

  test('every cuisine offered by the server has an English name, one added by a household stays as written', () {
    final source = File('../server/schemas.ts').readAsStringSync();
    final cuisines = List<String>.from(jsonDecode(RegExp(r'cuisines: (\[".*?\])').firstMatch(source)![1]!) as List);
    expect(cuisines, hasLength(greaterThan(10)));
    Intl.defaultLocale = 'en';
    expect([for (final c in cuisines) if (nomCuisine(c) == c) c], isEmpty);
    expect(nomCuisine('bretonne'), 'bretonne');
    Intl.defaultLocale = 'fr';
    expect(nomCuisine('mexicaine'), 'mexicaine');
  });

  testWidgets('the cuisine of a recipe is told in English in the filters and on its page', (tester) async {
    await ouvrirRecettesEn(tester);
    final nom = nomCuisine(recette['cuisine']);
    expect(nom, isNot(recette['cuisine']));
    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text(nom), 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text(nom));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(RegExp(r'^See \d')));
    await tester.pumpAndSettle();
    expect(find.text(nom), findsOneWidget);
    await tester.tap(find.text('Dinde tomate'));
    await tester.pumpAndSettle();
    expect(find.textContaining('$nom cooking', skipOffstage: false), findsWidgets);
    expect(find.textContaining('${recette['cuisine']}', skipOffstage: false), findsNothing);
  });

  testWidgets('an app set to English gets the English recipe sheet, from tabs to nutrition', (tester) async {
    await ouvrirRecettesEn(tester);
    await tester.tap(find.text('Dinde tomate'));
    await tester.pumpAndSettle();
    expect(find.text('4 portions'), findsOneWidget);
    expect(find.text('In your week'), findsOneWidget);
    expect(find.text('Ingredients'), findsOneWidget);
    expect(find.text('Steps'), findsOneWidget);
    expect(find.textContaining('3 days in the fridge'), findsOneWidget);
    expect(find.text('Can be frozen'), findsOneWidget);
    expect(find.text('Add a note'), findsOneWidget);
    expect(find.byTooltip('Add to favorites'), findsOneWidget);
    expect(find.byTooltip('Edit'), findsOneWidget);
    await tester.tap(find.byTooltip('Add portions: Dinde tomate'));
    await tester.pumpAndSettle();
    expect(find.text('6 portions'), findsOneWidget);

    await tester.ensureVisible(find.text('Nutrition'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nutrition'));
    await tester.pumpAndSettle();
    expect(find.text('In one portion'), findsOneWidget);
    expect(find.text('protein'), findsOneWidget);
    expect(find.text('of which sugars'), findsOneWidget);
    expect(find.text('fat'), findsOneWidget);
  });

  testWidgets('an app set to English gets the English recipe editor', (tester) async {
    await ouvrirRecettesEn(tester);
    await tester.tap(find.text('Dinde tomate'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Edit the recipe'), findsOneWidget);
    expect(find.text('Recipe name'), findsOneWidget);
    expect(find.text('eaten cold'), findsOneWidget);
    expect(find.text('Quantities as bought'), findsOneWidget);
    expect(find.text('An ingredient'), findsOneWidget);
    expect(find.text('A step'), findsOneWidget);
    expect(find.text('Save the recipe'), findsOneWidget);
  });
}
