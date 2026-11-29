import 'package:batch_cooking/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });
  // la langue retenue vit dans Intl.defaultLocale : on la rend au français pour la suite
  tearDown(() => Intl.defaultLocale = null);

  testWidgets('an English phone gets the English onboarding', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    await tester.pumpWidget(BatchApp(client: fakeServer(<String>[]), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(find.text('Family batch cooking'), findsOneWidget);
    expect(find.text('How it works'), findsOneWidget);
    expect(find.text('Pick the week\'s recipes'), findsOneWidget);
    expect(find.text('Create our household'), findsOneWidget);
    await tester.tap(find.text('Create our household'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create the household'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your first name'), findsOneWidget);
    expect(find.text('Cocotte'), findsNothing);
  });

  testWidgets('an English phone gets the English household tab, with English numbers and dates', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    await tester.pumpWidget(BatchApp(client: fakeServer(<String>[]), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(find.text('Household'), findsWidgets);
    await tester.tap(find.text('Household').last);
    await tester.pumpAndSettle();
    expect(find.text('Monthly goal'), findsOneWidget);
    expect(find.text('1 of 4 week within budget'), findsOneWidget);
    expect(find.text('€12.50 under budget'), findsOneWidget);
    expect(find.text('Log spending · week of Sep 7'), findsOneWidget);
    expect(find.text('Alex (you)'), findsOneWidget);
    expect(find.text('25 portions a week, based on everyone\'s meals'), findsOneWidget);
    expect(find.text('Add a person'), findsOneWidget);
    expect(find.text('Weekly budget'), findsOneWidget);
    expect(find.text('Alex added Emma'), findsOneWidget);
    await tester.tap(find.text('Recent activity'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^Sat \d{1,2}:\d\d ?[AP]M$')), findsNWidgets(2));
    expect(find.text('Sep 19'), findsOneWidget);
  });
}
