import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/catalogue.dart';
import 'fixtures/foyer.dart';

List<Map<String, Object?>> deck() => [duCatalogue('c1', 'Curry de pois chiches'), duCatalogue('c2', 'Gratin de courge')];

void main() {
  testWidgets('finishing the questionnaire deals 15 catalogue cards, skippable, before the proposed week', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({'questionnaire-etape': 7});
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(client: serveurCatalogue(calls, [], moi: nouveauFoyer(), decouvrir: deck), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('C\'est parti'));
    await tester.pumpAndSettle();
    expect(find.text('Tes goûts'), findsOneWidget);
    expect(calls, contains('GET /decouvrir?n=15'));
    // la semaine sera proposée juste après : pas de « Cette semaine » ici
    expect(find.byTooltip('Cette semaine'), findsNothing);
    expect(find.byTooltip('J\'aime'), findsOneWidget);
    expect(calls, isNot(contains('POST /semaines/2026-W40/proposer')));

    await tester.tap(find.text('Plus tard'));
    await tester.pumpAndSettle();
    expect(find.text('Semaine du 28 sept.'), findsOneWidget);
    expect(calls, contains('POST /semaines/2026-W40/proposer'));
  });

  testWidgets('a member who joins answers the same deck after their profile, then lands on the week', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: serveurCatalogue([], corps, decouvrir: deck), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rejoindre un foyer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ABCDEFGH');
    await tester.tap(find.text('Entrer'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Pas dans la liste'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pas dans la liste'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Noé');
    await tester.tap(find.text('Rejoindre le foyer'));
    await tester.pumpAndSettle();
    expect(find.text('Bienvenue Noé !'), findsOneWidget);
    await tester.tap(find.text('C\'est parti'));
    await tester.pumpAndSettle();

    expect(find.text('Tes goûts'), findsOneWidget);
    expect(find.text('1 sur 2'), findsOneWidget);
    await tester.tap(find.byTooltip('J\'aime'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Passer'));
    await tester.pumpAndSettle();
    expect(corps, containsAllInOrder([
      {'PUT /recettes/c1/avis': {'avis': 'aime'}},
      {'PUT /recettes/c2/avis': {'avis': 'passe'}},
    ]));
    expect(find.text('C\'est noté ! Les semaines proposées partiront de tes goûts.'), findsOneWidget);
    await tester.tap(find.text('C\'est parti'));
    await tester.pumpAndSettle();
    expect(find.text('Semaine du 28 sept.'), findsOneWidget);
  });
}
