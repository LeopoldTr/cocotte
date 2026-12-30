// Un plat avec un légume que quelqu'un préfère éviter le dit partout où on le choisit : « Toutes nos recettes », « Remplacer », sa fiche.
import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/main.dart';
import 'package:batch_cooking/recettes/bibliotheque.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/foyer.dart';
import 'fixtures/plan.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

const _phrase = 'Marie préfère éviter courgettes : courgette';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  final gratin = {...recette, 'id': 'gratin', 'nom': 'Gratin de courgettes', 'a_eviter': [_phrase]};
  final dahl = {...recette, 'id': 'dahl', 'nom': 'Dahl de lentilles corail', 'a_eviter': <String>[]};

  testWidgets('the library names who would rather avoid a dish, only on that dish', (tester) async {
    final serveur = serveurPlan(semaineAChoisir(), {'GET /recettes': () => [gratin, dahl]});
    await tester.pumpWidget(BatchApp(client: serveur, today: DateTime(2026, 9, 26, 20)));
    await tester.pumpAndSettle();
    await toutesNosRecettes(tester);
    final mention = find.descendant(of: find.byType(RecetteTile), matching: find.text(_phrase));
    expect(mention, findsOneWidget);
    expect(find.descendant(of: find.widgetWithText(RecetteTile, 'Gratin de courgettes'), matching: mention), findsOneWidget);
  });

  testWidgets('the Recettes tab says it, to the eye and to a screen reader', (tester) async {
    final serveur = serveurPlan(semaineAChoisir(), {'GET /recettes': () => [gratin, dahl]});
    await tester.pumpWidget(BatchApp(client: serveur, today: DateTime(2026, 9, 26, 20)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recettes').last);
    await tester.pumpAndSettle();
    expect(find.text(_phrase), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(_phrase)), findsOneWidget);
  });

  testWidgets('a replacement says it before it is picked', (tester) async {
    final serveur = serveurPlan(null, {'GET /semaines/2026-W40/plan/plats/tajine': () => [gratin, dahl]});
    await tester.pumpWidget(BatchApp(client: serveur, today: DateTime(2026, 9, 29, 18, 40)));
    await tester.pumpAndSettle();
    await ouvrirLeJour(tester, 'mercredi');
    await tester.pumpAndSettle();
    for (final id in ['options-mercredi-soir', 'remplacer-plat']) {
      final cible = find.bySemanticsIdentifier(id).first;
      await tester.ensureVisible(cible);
      await tester.pumpAndSettle();
      await tester.tap(cible);
      await tester.pumpAndSettle();
    }
    expect(find.text(_phrase), findsOneWidget);
    await accessible(tester);
  });

  test('a taste just changed refreshes what the recipes say', () async {
    var lues = 0;
    final client = MockClient((r) async => switch ('${r.method} ${r.url.path}') {
      'GET /recettes' => json([if (++lues > 0) gratin]),
      _ => json(<String, Object?>{}),
    });
    final s = AppState(Api(client: client), espace: 'e1', onLogout: () {}, today: DateTime(2026, 9, 29))..me = moiFixture();
    await s.modifierMembre('m2', {'preferences': {'a_eviter': ['courgettes']}});
    await pumpEventQueue();
    expect(s.recettes.single['a_eviter'], [_phrase]);
    await s.modifierMembre('m2', {'profil': {'part': 1}});
    await pumpEventQueue();
    expect(lues, 1);
  });
}
