import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/catalogue.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

final curry = duCatalogue('c1', 'Curry de pois chiches');

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  // mercredi : le plan de W39 a commencé lundi, sans menu ; l'app prépare W40. Chaque relecture repasse par W39.
  testWidgets('a week already under way without a menu never fills itself, at launch nor back from Foyer', (tester) async {
    final calls = <String>[];
    var prochaine = semaineVide('2026-W40');
    final serveur = serveurCatalogue(
      calls,
      [],
      recettes: [{...recette}, curry],
      routes: {
        'GET /semaines/2026-W39': (_) => json(semaineVide('2026-W39')),
        'GET /semaines/2026-W40': (_) => json(prochaine),
        'POST /semaines/2026-W40/proposer': (_) => json(prochaine = semaineChoisie([curry])),
        'POST /semaines/2026-W39/proposer': (_) => json({...semaineChoisie([curry]), 'semaine': '2026-W39'}),
      },
    );
    // un vrai réseau : l'écran se dessine entre deux réponses
    await tester.pumpWidget(BatchApp(client: MockClient((r) => Future.delayed(const Duration(milliseconds: 300), () => relayer(serveur, r))), today: DateTime(2026, 9, 23)));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /semaines/2026-W40/proposer'));

    await tester.tap(find.text('Foyer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semaine'));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains('POST /semaines/2026-W39/proposer')));
    expect(calls.where((c) => c == 'POST /semaines/2026-W40/proposer'), hasLength(1));
  });

  testWidgets('a week skipped for the next one, already validated, never fills itself while everything loads', (tester) async {
    final calls = <String>[];
    final serveur = serveurCatalogue(
      calls,
      [],
      recettes: [{...recette}, curry],
      routes: {
        'GET /semaines/2026-W40': (_) => json(semaineVide('2026-W40')),
        'GET /semaines/2026-W41': (_) => json({...semaineAvecCourses(), 'semaine': '2026-W41', 'debut_plan': '2026-10-05'}),
        'POST /semaines/2026-W40/proposer': (_) => json(semaineChoisie([curry])),
      },
    );
    var n = 0;
    await tester.pumpWidget(
      BatchApp(
        // les trois semaines arrivent l'une après l'autre
        client: MockClient((r) => Future.delayed(Duration(milliseconds: 300 * (r.url.path.startsWith('/semaines') ? ++n : 1)), () => relayer(serveur, r))),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    expect(calls, contains('GET /semaines/2026-W41'));
    expect(calls, isNot(contains('POST /semaines/2026-W40/proposer')));
  });
}
