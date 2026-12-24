import 'package:batch_cooking/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('the household connects its own assistant with the MCP address and a one-time code, and can disconnect it', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    addTearDown(tester.view.reset);
    final copies = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copies.add((call.arguments as Map)['text'] as String);
      return null;
    });
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ton assistant'));
    await tester.pumpAndSettle();

    expect(find.text('https://batch.tripot.dev/mcp'), findsOneWidget);
    // depuis Foyer, pas de semaine nommée
    expect(find.bySemanticsLabel('3. Demande-lui ta semaine'), findsOneWidget);
    await tester.tap(find.byTooltip('Copier l\'adresse'));
    await tester.pumpAndSettle();
    expect(copies.last, 'https://batch.tripot.dev/mcp');

    // le code n'est demandé qu'au toucher : il expire vite
    expect(calls.where((c) => c == 'POST /moi/assistant'), isEmpty);
    await tester.tap(find.text('Obtenir un code'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c == 'POST /moi/assistant'), hasLength(1));
    expect(find.text('K7QF-2MZD'), findsOneWidget);
    expect(find.bySemanticsLabel('Code K 7 Q F - 2 M Z D'), findsOneWidget);
    await tester.tap(find.byTooltip('Copier le code'));
    await tester.pumpAndSettle();
    expect(copies.last, 'K7QF-2MZD');

    await tester.tap(find.text('Déconnecter mes assistants'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Déconnecter'));
    await tester.pumpAndSettle();
    expect(calls, contains('DELETE /moi/assistants'));
    expect(find.text('Assistants déconnectés'), findsOneWidget);
    // le code effacé par le serveur ne reste pas à l'écran
    expect(find.text('K7QF-2MZD'), findsNothing);
    expect(find.text('Obtenir un code'), findsOneWidget);

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  });
}
