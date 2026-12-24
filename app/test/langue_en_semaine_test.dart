import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/plan.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });
  // la langue retenue vit dans Intl.defaultLocale : on la rend au français pour la suite
  tearDown(() => Intl.defaultLocale = null);

  testWidgets('an English phone picks, confirms and reads the week in English', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    await tester.pumpWidget(BatchApp(client: fakeServer(<String>[]), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(find.text('No week fits'), findsOneWidget);
    await tester.tap(find.bySemanticsIdentifier('choisir-moi-meme'));
    await tester.pumpAndSettle();
    expect(find.text('Ideas from your assistant'), findsOneWidget);
    final liste = find.descendant(of: find.byType(RefreshIndicator), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text('All our recipes'), 200, scrollable: liste);
    await tester.tap(find.text('All our recipes'));
    await tester.pumpAndSettle();
    expect(find.textContaining('€2.44/portion'), findsOneWidget);
    await tester.tap(find.text('Dinde tomate'));
    await tester.pumpAndSettle();
    expect(find.text('Added'), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.byType(NavigationBar))).hideCurrentSnackBar();
    await tester.pumpAndSettle();
    expect(find.text('4 of 20 portions'), findsOneWidget);
    expect(find.text('1 dish, €112.40'), findsOneWidget);
    expect(find.text('€13 over your budget'), findsOneWidget);
    await tester.tap(find.byTooltip('Add portions: Dinde tomate'));
    await tester.pumpAndSettle();
    expect(find.text('6 of 20 portions'), findsOneWidget);
    expect(find.byTooltip('Remove portions: Dinde tomate'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'All good'));
    await tester.pumpAndSettle();
    expect(find.text('Sunday, one dish on the stove'), findsOneWidget);
    expect(find.text('What will happen'), findsOneWidget);
    await tester.ensureVisible(find.text('Confirm the week'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm the week'));
    Future<void> attendre() => tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    await attendre();
    expect(find.text('Groceries ready.'), findsOneWidget);
    expect(find.text('View'), findsOneWidget);
    await tester.tap(find.text('Groceries').last);
    await attendre();
    await tester.tap(find.text('Week').last);
    await attendre();
    expect(find.text('lunch dinde tomate'), findsNWidgets(3));
    await ouvrirLeJour(tester, 'lundi');
    expect(find.text('2 portions'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    await ouvrirLeJour(tester, 'mercredi');
    expect(find.text('Take out of the freezer that evening'), findsOneWidget);
    await retourSemaine(tester);
    await tester.ensureVisible(find.text('Edit the selection'));
    expect(find.text('Edit the selection'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
