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
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    await ouvrirAvec(tester, semaineAvecAlertes());
    await tester.tap(find.text('Recipes').first);
    await tester.pumpAndSettle();
  }

  testWidgets('an English phone gets the English Recipes tab, with its filters', (tester) async {
    await ouvrirRecettesEn(tester);
    expect(find.widgetWithText(TextField, 'Search'), findsOneWidget);
    expect(find.text('Filters'), findsOneWidget);
    expect(find.text('Discover recipes'), findsOneWidget);
    expect(find.text('Dinde tomate'), findsOneWidget);
    expect(find.textContaining('€2.44/portion'), findsWidgets);
    expect(find.text('4 portions'), findsWidgets);

    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    expect(find.text('Max price per portion'), findsOneWidget);
    expect(find.text('Max total time'), findsOneWidget);
    expect(find.text('Already cooked'), findsOneWidget);
    expect(find.text('Diet'), findsOneWidget);
    expect(find.text('Only the liked ones'), findsOneWidget);
    expect(find.text('Reset'), findsOneWidget);
    expect(find.text('See 2 recipes'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'Vegetarian'));
    await tester.pumpAndSettle();
    expect(find.text('See 1 recipe'), findsOneWidget);
    await tester.tap(find.text('See 1 recipe'));
    await tester.pumpAndSettle();
    expect(find.text('Dinde tomate'), findsNothing);
    expect(find.text('Tofu satay'), findsOneWidget);
    expect(find.byTooltip('Remove the Vegetarian filter'), findsOneWidget);
  });

  testWidgets('an English phone gets the English recipe sheet, from tabs to nutrition', (tester) async {
    await ouvrirRecettesEn(tester);
    await tester.tap(find.text('Dinde tomate'));
    await tester.pumpAndSettle();
    expect(find.text('In my week: 4 portions'), findsOneWidget);
    expect(find.text('Ingredients'), findsOneWidget);
    expect(find.text('Steps'), findsOneWidget);
    expect(find.textContaining('3 days in the fridge'), findsOneWidget);
    expect(find.textContaining('can be frozen'), findsOneWidget);
    expect(find.textContaining('kcal/portion'), findsOneWidget);
    expect(find.text('Add a note'), findsOneWidget);
    expect(find.byTooltip('Add to favorites'), findsOneWidget);
    expect(find.byTooltip('Edit'), findsOneWidget);
    expect(find.byTooltip('Show for 4 portions'), findsOneWidget);
    await tester.tap(find.byTooltip('Add portions: Dinde tomate'));
    await tester.pumpAndSettle();
    expect(find.text('In my week: 6 portions'), findsOneWidget);

    await tester.tap(find.text('Nutrition'));
    await tester.pumpAndSettle();
    expect(find.text('per portion'), findsOneWidget);
    expect(find.text('protein'), findsOneWidget);
    expect(find.text('of which sugars'), findsOneWidget);
    expect(find.text('fat'), findsOneWidget);
  });

  testWidgets('an English phone gets the English recipe editor', (tester) async {
    await ouvrirRecettesEn(tester);
    await tester.tap(find.text('Dinde tomate'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Edit the recipe'), findsOneWidget);
    expect(find.text('Recipe name'), findsOneWidget);
    expect(find.text('Description (optional)'), findsOneWidget);
    expect(find.text('Eaten cold'), findsOneWidget);
    expect(find.text('Quantities for 4 portions, as bought'), findsOneWidget);
    expect(find.text('Add an ingredient'), findsOneWidget);
    expect(find.text('Add a step'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
  });
}
