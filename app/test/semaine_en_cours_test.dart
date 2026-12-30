import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/catalogue.dart';
import 'fixtures/etapes.dart';
import 'fixtures/foyer.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

final curry = duCatalogue('c1', 'Curry de pois chiches');

Map<String, Object?> validee(String id, {bool finie = false}) => {
  ...semaineVide(id),
  'menu': {
    'plats': [
      {'id': 'c1', 'nom': 'Curry de pois chiches', 'portions': 4},
    ],
    'session': [
      etape([['Cuire.']], pour: ['c1'], fait: finie),
    ],
  },
};

// Un foyer qui arrive en milieu de semaine peut composer la semaine en cours, pour les repas qui restent. W39 : du 21 au 27 septembre.
void main() {
  late Map<String, Map<String, Object?>> semaines;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
    semaines = {};
  });

  Future<AppState> lancer(DateTime today) async {
    final client = MockClient(
      (r) async => switch ('${r.method} ${r.url.path}') {
        'GET /moi' => json(moiFixture()),
        'GET /recettes' => json([recette]),
        'GET /catalogue' => json(<Object>[]),
        'POST /semaines/2026-W39/plan' => json(semaines['2026-W39'] = validee('2026-W39')),
        final route when route.startsWith('GET /semaines/') => json(semaines[r.url.pathSegments[1]] ?? semaineVide(r.url.pathSegments[1])),
        _ => json({'erreurs': ['introuvable']}, 404),
      },
    );
    final s = AppState(Api(client: client, jeton: 'tok'), espace: 'e1', onLogout: () {}, today: today);
    await s.refresh();
    return s;
  }

  for (final (nom, jour) in [('wednesday', 23), ('sunday', 27)]) {
    test('composed on $nom, the week under way becomes the active one and stays so until its session is done', () async {
      final today = DateTime(2026, 9, jour, 15);
      var s = await lancer(today);
      expect(s.semaine, '2026-W40');
      await s.composer(s.aComposer!['semaine'] as String);
      expect((s.semaine, s.affichee, s.suivante?['semaine']), ('2026-W39', '2026-W39', '2026-W40'));
      expect(s.aComposer, isNull);
      await s.valider('2026-W39');
      // l'app rouverte, la cuisine et les courses sont encore celles de cette semaine
      s = await lancer(today);
      expect(s.semaine, '2026-W39');
      semaines['2026-W40'] = validee('2026-W40');
      semaines['2026-W39'] = validee('2026-W39', finie: true);
      await s.refresh();
      expect(s.semaine, '2026-W40');
    });
  }

  test('next week, already validated, does not take over the one being composed, and › goes back to it', () async {
    semaines['2026-W40'] = validee('2026-W40');
    final s = await lancer(DateTime(2026, 9, 23));
    await s.composer('2026-W39');
    expect(s.semaine, '2026-W39');
    await s.refresh();
    expect(s.semaine, '2026-W39');
    await s.semaineSuivante();
    expect((s.semaine, s.affichee), ('2026-W40', '2026-W40'));
  });

  test('is not offered once its last dinner is over, nor when a menu exists', () async {
    expect((await lancer(DateTime(2026, 9, 27, 20))).aComposer, isNotNull);
    expect((await lancer(DateTime(2026, 9, 27, 21))).aComposer, isNull);
    semaines['2026-W39'] = validee('2026-W39', finie: true);
    expect((await lancer(DateTime(2026, 9, 26))).aComposer, isNull);
  });

  testWidgets('‹ then « Composer cette semaine » proposes dishes for the week under way', (tester) async {
    final calls = <String>[];
    var w39 = semaineVide('2026-W39');
    final serveur = serveurCatalogue(
      calls,
      [],
      recettes: [{...recette}, curry],
      semaine: semaineChoisie([curry]),
      routes: {
        'GET /semaines/2026-W39': (_) => json(w39),
        'POST /semaines/2026-W39/proposer': (_) => json(w39 = {...semaineChoisie([curry]), 'semaine': '2026-W39'}),
      },
    );
    await tester.pumpWidget(BatchApp(client: serveur, today: DateTime(2026, 9, 23)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Semaine précédente'));
    await tester.pumpAndSettle();
    expect(find.textContaining('seuls les repas qui restent'), findsOneWidget);
    expect(find.textContaining('rien n\'a été cuisiné'), findsNothing);
    await tester.tap(find.text('Composer cette semaine'));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /semaines/2026-W39/proposer'));
    expect(find.text('C\'est bon'), findsOneWidget);
    expect(find.text('Composer la semaine en cours'), findsNothing);
  });
}
