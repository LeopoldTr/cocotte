
import 'package:batch_cooking/core/assiette.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/espaces.dart';
import 'fixtures/foyer.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('joining with a spaced lowercase code lets me claim my profile, the other phone being disconnected after confirming', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    final calls = <String>[];
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls, corps: corps), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rejoindre un foyer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'abcd efgh');
    await tester.tap(find.text('Entrer'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'POST /foyers/personnes': {'code': 'abcd efgh'},
    });
    expect(find.text('Quelle assiette est la tienne\u00a0?'), findsOneWidget);
    // Alex et Marie ont déjà l'app, Emma pas encore
    expect(find.text('Déjà sur un autre téléphone, qui sera déconnecté'), findsNWidgets(2));
    // une enfant a une petite portion dans son assiette
    Assiette assietteDe(String nom) => tester.widget(find.descendant(of: find.byKey(ValueKey('membre-$nom')), matching: find.byType(Assiette)));
    expect([for (final nom in ['alex', 'marie', 'emma']) assietteDe(nom).enfant], [false, false, true]);

    await tester.tap(find.text('Alex'));
    await tester.pumpAndSettle();
    expect(find.text('Ce profil est utilisé sur un autre téléphone, qui sera déconnecté.'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains('POST /foyers/rejoindre')));
    await tester.tap(find.text('Alex'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('C\'est moi'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'POST /foyers/rejoindre': {'code': 'abcd efgh', 'membre': 'm1'},
    });
    expect(await jetonAffiche(), 'tok2');
    expect(find.text('Bienvenue Alex !'), findsOneWidget);

    await tester.tap(find.text('Végé'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /membres/m1': {
        'profil': {'regime': 'vegetarien'},
      },
    });
    await tester.tap(find.text('C\'est parti'));
    await tester.pumpAndSettle();
    expect(find.text('Semaine du 28 sept.'), findsOneWidget);
  });

  testWidgets('an unknown code is explained under the form, and a newcomer joins with a first name', (tester) async {
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer([], corps: corps), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rejoindre un foyer'));
    await tester.pumpAndSettle();
    final code = find.byType(TextField);
    await tester.enterText(code, 'ZZZ');
    await tester.tap(find.text('Entrer'));
    await tester.pumpAndSettle();
    expect(find.text('Aucun foyer n\'a ce code.'), findsOneWidget);

    await tester.enterText(code, 'ABCDEFGH');
    await tester.tap(find.text('Entrer'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Pas dans la liste'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pas dans la liste'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rejoindre le foyer'));
    await tester.pumpAndSettle();
    expect(find.text('Indique ton prénom'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Sam');
    await tester.pump();
    expect(find.text('Indique ton prénom'), findsNothing);
    await tester.tap(find.text('Rejoindre le foyer'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'POST /foyers/rejoindre': {'code': 'ABCDEFGH', 'nom': 'Sam'},
    });
    expect(find.text('Bienvenue Sam !'), findsOneWidget);
  });

  testWidgets('an invitation link opens the join screen with its code filled in, and back still leads home', (tester) async {
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer([], corps: corps), today: DateTime(2026, 9, 26), codeInvitation: 'ABCDEFGH'));
    await tester.pumpAndSettle();
    expect(find.text('Ton code d\'invitation'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'ABCDEFGH');
    await tester.tap(find.text('Entrer'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'POST /foyers/personnes': {'code': 'ABCDEFGH'},
    });
    expect(find.text('Pas dans la liste'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Ton code d\'invitation'), findsOneWidget, reason: 'qui → code');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Créer notre foyer'), findsOneWidget);
  });

  testWidgets('without network, joining says so in French under the form', (tester) async {
    await tester.pumpWidget(BatchApp(client: MockClient((_) async => throw http.ClientException('hors ligne')), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rejoindre un foyer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ABCDEFGH');
    await tester.tap(find.text('Entrer'));
    await tester.pumpAndSettle();
    expect(find.text('Pas de connexion, réessaie plus tard.'), findsOneWidget);
  });
}
