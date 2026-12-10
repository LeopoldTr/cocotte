import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/espaces.dart';
import 'fixtures/foyer.dart';
import 'fixtures/serveur.dart';

void main() {
  final today = DateTime(2026, 9, 26);

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('an invitation link to another household, opened while signed in, offers to join it next to the current one', (tester) async {
    final arcs = fakeServer([], moi: lesArcs(moiFixture()));
    await tester.pumpWidget(BatchApp(client: parJeton({'tok': fakeServer([], withWeek: true), 'tok2': arcs}, arcs), today: today, codeInvitation: 'arcs-2026'));
    await tester.pumpAndSettle();
    expect(find.text('Rejoindre un autre foyer'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'ARCS2026'), findsOneWidget);
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Emma'));
    await tester.pumpAndSettle();
    expect(find.text('Bienvenue Emma !'), findsOneWidget);
    expect([for (final e in (await foyersEnregistres())['liste'] as List) e['jeton']], ['tok', 'tok2']);
  });

  testWidgets('the link of a household already on the phone shows it', (tester) async {
    FlutterSecureStorage.setMockInitialValues(deuxFoyers());
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(client: parJeton({'tok': fakeServer([]), 'arcs': fakeServer(calls, moi: lesArcs(moiFixture()))}, fakeServer([])), today: today, codeInvitation: 'ARCS2026'));
    await tester.pumpAndSettle();
    expect(calls, contains('GET /moi'));
    expect(find.byTooltip('Changer de foyer (actuel : Les Arcs)'), findsOneWidget);
    expect(find.text('Rejoindre un autre foyer'), findsNothing);
  });

  testWidgets('the link of the current household, or no link, says nothing', (tester) async {
    await tester.pumpWidget(BatchApp(client: fakeServer([], withWeek: true), today: today, codeInvitation: 'abcdefgh'));
    await tester.pumpAndSettle();
    expect(find.text('Rejoindre un autre foyer'), findsNothing);
    expect(find.byTooltip('Changer de foyer (actuel : Foyer Test)'), findsOneWidget);

    await tester.pumpWidget(BatchApp(key: UniqueKey(), client: fakeServer([], withWeek: true), today: today));
    await tester.pumpAndSettle();
    expect(find.text('Rejoindre un autre foyer'), findsNothing);
  });
}
