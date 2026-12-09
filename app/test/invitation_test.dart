import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/serveur.dart';

void main() {
  const message = 'Tu es déjà dans un foyer : quitte-le (Foyer › Compte et données) pour rejoindre celui de ce lien.';

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('an invitation link to another household, opened while signed in, says to leave the current one first', (tester) async {
    await tester.pumpWidget(BatchApp(client: fakeServer([], withWeek: true), today: DateTime(2026, 9, 26), codeInvitation: 'ZZZZ9999'));
    await tester.pumpAndSettle();
    expect(find.text(message), findsOneWidget);
    expect(find.text('Rejoindre un foyer'), findsNothing);
  });

  testWidgets('the link of the current household, or no link, says nothing', (tester) async {
    await tester.pumpWidget(BatchApp(client: fakeServer([], withWeek: true), today: DateTime(2026, 9, 26), codeInvitation: 'abcdefgh'));
    await tester.pumpAndSettle();
    expect(find.text(message), findsNothing);

    await tester.pumpWidget(BatchApp(key: UniqueKey(), client: fakeServer([], withWeek: true), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(find.text(message), findsNothing);
  });
}
