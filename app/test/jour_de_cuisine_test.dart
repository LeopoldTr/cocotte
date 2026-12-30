import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/core/weeks.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/etapes.dart';
import 'fixtures/foyer.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

Map<String, Object?> validee(String id, {bool finie = false, bool enRoute = false}) => {
  ...semaineVide(id),
  'menu': {
    'plats': [
      {'id': 'r1', 'nom': 'Dinde tomate', 'portions': 4},
    ],
    'session': [
      etape([['Cuire.']], pour: ['r1'], fait: finie),
    ],
    if (enRoute) 'en_route': true,
  },
};

// W39 : du 21 au 27 septembre ; W40 commence le lundi 28.
void main() {
  late Map<String, Map<String, Object?>> semaines;
  var reseau = true;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
    semaines = {};
    reseau = true;
  });

  MockClient serveur() => MockClient((r) async {
    if (!reseau) throw ClientException('coupé');
    return switch ('${r.method} ${r.url.path}') {
      'GET /moi' => json(moiFixture()),
      'GET /recettes' => json([recette]),
      'GET /catalogue' => json(<Object>[]),
      final route when route.startsWith('GET /semaines/') => json(semaines[r.url.pathSegments[1]] ?? semaineVide(r.url.pathSegments[1])),
      _ => json({'erreurs': ['introuvable']}, 404),
    };
  });

  Future<AppState> lancer(DateTime today) async {
    final s = AppState(Api(client: serveur(), jeton: 'tok'), espace: 'e1', onLogout: () {}, today: today);
    await s.refresh();
    return s;
  }

  for (final (nom, jour) in [('friday', 25), ('saturday', 26), ('sunday', 27)]) {
    test('a week composed under way on another phone is the one this phone opens on, $nom', () async {
      semaines['2026-W39'] = validee('2026-W39', enRoute: true);
      semaines['2026-W40'] = validee('2026-W40');
      final today = DateTime(2026, 9, jour, 15);
      expect((await lancer(today)).semaine, '2026-W39');
      // rouvert sans réseau, pareil
      reseau = false;
      expect((await lancer(today)).semaine, '2026-W39');
      // tout est cuisiné : on prépare la suivante
      reseau = true;
      semaines['2026-W39'] = validee('2026-W39', enRoute: true, finie: true);
      expect((await lancer(today)).semaine, '2026-W40');
    });
  }

  test('an ordinary week still gives way on friday', () async {
    semaines['2026-W39'] = validee('2026-W39');
    expect((await lancer(DateTime(2026, 9, 24, 15))).semaine, '2026-W39');
    expect((await lancer(DateTime(2026, 9, 25, 15))).semaine, '2026-W40');
  });

  test('the first days still served by the week before are read there', () async {
    semaines['2026-W39'] = validee('2026-W39');
    semaines['2026-W40'] = {...semaineVide('2026-W40'), 'depart': 5, 'debut_plan': '2026-09-25', 'deja_prevus': 3};
    final s = await lancer(DateTime(2026, 9, 25, 15));
    // pas validée, elle ne se saute pas tant que son premier repas est à venir
    expect(s.semaine, '2026-W40');
    expect(s.planDu(DateTime(2026, 9, 27))?.$1['semaine'], '2026-W39');
    expect(s.planDu(DateTime(2026, 9, 28)), isNotNull);
    expect(s.planDu(DateTime(2026, 9, 28))?.$1['semaine'], '2026-W40');
  });

  for (final (nom, champs, texte) in [
    ('empty days', {'depart': 4, 'debut_plan': '2026-10-01', 'jours_vides': {'du': '2026-09-28', 'au': '2026-09-30'}}, 'Rien de prévu du lundi 28 septembre au mercredi 30 septembre : avec le nouveau jour de cuisine, cette semaine commence le jeudi 1 octobre.'),
    ('one empty day', {'depart': 2, 'debut_plan': '2026-09-29', 'jours_vides': {'du': '2026-09-28', 'au': '2026-09-28'}}, 'Rien de prévu le lundi 28 septembre : avec le nouveau jour de cuisine, cette semaine commence le mardi 29 septembre.'),
    ('days already planned', {'depart': 5, 'debut_plan': '2026-09-25', 'deja_prevus': 3}, 'Jusqu\'au dimanche 27 septembre, tes repas sont déjà prévus dans la semaine d\'avant. Celle-ci se cuisine ce jour-là et commence le lundi 28 septembre.'),
  ]) {
    testWidgets('a new cooking day explains the $nom', (tester) async {
      tester.view.physicalSize = const Size(1200, 4000);
      addTearDown(tester.view.reset);
      semaines['2026-W39'] = validee('2026-W39');
      semaines['2026-W40'] = {...semaineAvecAlertes(), ...champs};
      await tester.pumpWidget(BatchApp(client: serveur(), today: DateTime(2026, 9, 26, 15)));
      await tester.pumpAndSettle();
      expect(find.text(texte), findsOneWidget);
    });
  }

  test('a week that starts late is named after the first day it serves', () async {
    semaines['2026-W39'] = validee('2026-W39');
    semaines['2026-W40'] = {...semaineVide('2026-W40'), 'depart': 5, 'debut_plan': '2026-09-25', 'deja_prevus': 3};
    expect((await lancer(DateTime(2026, 9, 25, 15))).debutDe('2026-W40'), DateTime(2026, 9, 28));
  });

  testWidgets('a dish on the menu that no meal serves is told', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    addTearDown(tester.view.reset);
    final w = validee('2026-W39');
    final [premier as Map, ...autres] = (w['menu'] as Map)['plats'] as List;
    semaines['2026-W39'] = {
      ...w,
      'menu': {
        ...w['menu'] as Map,
        'plats': [
          {...premier, 'jours': <int>[], 'repas': <String>[], 'mangeurs': <Object>[], 'parts': <num>[]},
          {...premier, 'id': 'r2', 'nom': 'Chili', 'portions': 6, 'jours': [3], 'repas': ['soir'], 'mangeurs': [<String>[]], 'parts': [2.5]},
          ...autres,
        ],
      },
    };
    await tester.pumpWidget(BatchApp(client: serveur(), today: DateTime(2026, 9, 23, 15)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Aucun repas prévu pour : ${premier['nom']}, Chili (${portionsDe(3.5)}).'), findsOneWidget);
  });
}
