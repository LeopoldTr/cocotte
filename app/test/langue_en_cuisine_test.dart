import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/etapes.dart';
import 'fixtures/foyer.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });
  // la langue retenue vit dans Intl.defaultLocale : on la rend au français pour la suite
  tearDown(() => Intl.defaultLocale = null);

  testWidgets('an English phone cooks in English: card, steps, timer, hand-over to the next recipe', (tester) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    final today = DateTime(2026, 9, 26);
    final rappels = FakeRappels()..alarmesExactes = false;
    final session = [
      etape([
        ['Cuire ', mesure(15, 'min'), '.'],
      ], pour: ['dinde'], minuteurs: [15]),
      etape([
        ['Servir.'],
      ], pour: ['dinde']),
      etape([
        ['Mélanger.'],
      ], pour: ['salade']),
    ];
    await tester.pumpWidget(BatchApp(client: fakeServer([], withWeek: true, today: today, orchestree: session), today: today, rappels: rappels));
    await tester.pumpAndSettle();
    expect(find.text('Cooking session'), findsOneWidget);
    expect(find.text('2 recipes · 3 steps'), findsOneWidget);
    await ouvrirSession(tester);
    expect(find.text('Ingredients'), findsOneWidget);
    expect(find.textContaining('Step 1 of 2'), findsOneWidget);
    expect(find.byTooltip('Next step'), findsOneWidget);
    expect(find.byTooltip('Previous step'), findsOneWidget);
    expect(find.text('Already done'), findsOneWidget);

    await tester.tap(find.text('Start 15 min timer'));
    await tester.pumpAndSettle();
    expect(find.text('Dinde tomate step 1'), findsOneWidget);
    expect(find.text('Switching to Salade grecque'), findsOneWidget);
    expect(find.text('Stay'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('With the screen off, Android may ring timers late.'), findsOneWidget);
    expect(find.text('Allow'), findsOneWidget);
    await tester.tap(find.text('Done, next'));
    await tester.pumpAndSettle();
    expect(find.text('Recipe done: Salade grecque.'), findsOneWidget);

    await tester.tap(find.text('Ingredients'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ingredients for'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
