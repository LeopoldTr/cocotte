import 'dart:convert';

import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/core/weeks.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'fixtures/etapes.dart';
import 'fixtures/foyer.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

Map<String, Object?> validee(String semaine, {required bool finie}) => {
  ...semaineVide(semaine),
  'menu': {
    'plats': [
      {'id': 'r1', 'nom': 'Dinde tomate', 'portions': 4},
    ],
    'session': [
      etape([
        ['Cuire la dinde.'],
      ], min: 20, pour: ['r1'], fait: true),
      etape([
        ['Laver la salade.'],
      ], pour: ['r1'], fait: finie),
    ],
  },
};

// le foyer cuisine le dimanche ; les semaines absentes de [semaines] sont vides
Future<AppState> charge(DateTime today, Map<String, Map<String, Object?>> semaines) async {
  final client = MockClient(
    (r) async => switch ('${r.method} ${r.url.path}') {
      'GET /moi' => json(moiFixture()),
      'GET /recettes' => json([recette]),
      'GET /catalogue' => json(<Object>[]),
      final route when route.startsWith('GET /semaines/') => json(semaines[r.url.pathSegments[1]] ?? semaineVide(r.url.pathSegments[1])),
      _ => json({'erreurs': ['introuvable']}, 404),
    },
  );
  final s = AppState(Api(client: client, jeton: 'tok'), espace: 'e1', onLogout: () {}, today: today);
  await s.refresh();
  return s;
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  group('the active week', () {
    test('switches on friday for a sunday session, as before', () async {
      final en39 = {'2026-W39': validee('2026-W39', finie: false)};
      expect((await charge(DateTime(2026, 9, 24), en39)).semaine, '2026-W39');
      expect((await charge(DateTime(2026, 9, 25), en39)).semaine, '2026-W40');
    });

    test('moves to next week as soon as it is validated and the running session is finished', () async {
      final s = await charge(DateTime(2026, 9, 29), {'2026-W40': validee('2026-W40', finie: true), '2026-W41': validee('2026-W41', finie: false)});
      expect(s.semaine, '2026-W41');
      expect(s.week?['semaine'], '2026-W41');
      expect(s.semainePassee?['semaine'], '2026-W40');
      expect(s.suivante?['semaine'], '2026-W42');
      // aujourd'hui se lit toujours dans la semaine en cours de consommation
      expect(s.menuDu(DateTime(2026, 9, 29)), isNotNull);
    });

    test('moves to next week when it is validated and the running week has no menu', () async {
      final s = await charge(DateTime(2026, 9, 26), {'2026-W41': validee('2026-W41', finie: false)});
      expect(s.semaine, '2026-W41');
    });

    test('stays while the running session is in progress: both shopping lists are offered', () async {
      final s = await charge(DateTime(2026, 9, 29), {'2026-W40': validee('2026-W40', finie: false), '2026-W41': validee('2026-W41', finie: false)});
      expect(s.semaine, '2026-W40');
      expect(s.deuxListes, isTrue);
      expect(s.semaineCourses, '2026-W40');
      s.voirCourses('2026-W41');
      expect(s.listeCourses?['semaine'], '2026-W41');
      // la veille de chacune des deux sessions
      expect(s.rappelsAVenir.map((r) => r.$2), contains('Demain, batch : les courses sont faites ?'));
      expect(s.rappelsAVenir.where((r) => r.$1 == DateTime(2026, 10, 3, 19)), hasLength(1));
    });

    test('a session is finished once every step is ticked', () {
      expect(sessionFinie(validee('2026-W40', finie: true)), isTrue);
      expect(sessionFinie(validee('2026-W40', finie: false)), isFalse);
      expect(sessionFinie(semaineVide('2026-W40')), isFalse);
    });
  });

  testWidgets('the week title is centered, and stays on screen at 200 % text', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    // le libellé le plus long : « Semaine du 28 sept. » ; semaine validée, la saisie d'une envie déborde déjà à 200 % sur main
    await tester.pumpWidget(BatchApp(client: fakeServer([], withWeek: true), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(tester.widget<AppBar>(find.byType(AppBar)).centerTitle, isTrue);
    final titre = find.text('Semaine du 28 sept.');
    expect(titre, findsOneWidget);
    final precedente = tester.getCenter(find.byTooltip('Semaine précédente'));
    final suivante = tester.getCenter(find.byTooltip('Semaine suivante'));
    expect((precedente.dx + suivante.dx) / 2, moreOrLessEquals(180, epsilon: 1));
    expect(tester.getRect(titre).left, greaterThanOrEqualTo(0));
    expect(tester.getRect(titre).right, lessThanOrEqualTo(360));
  });

  testWidgets('next week is chosen and validated from Semaine while this one is cooked, and Courses offers both lists', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    final serveur = fakeServer(calls);
    // le faux serveur ne sait choisir et valider que la semaine 40 : on lui relaie la 41, renommée dans la réponse
    Future<http.Response> versW41(http.Request r) async {
      calls.add('${r.method} ${r.url.path}');
      final relais = await relayer(serveur, http.Request(r.method, r.url.replace(path: r.url.path.replaceFirst('W41', 'W40')))..body = r.body);
      if (relais.statusCode >= 300) return relais;
      return json({...jsonDecode(utf8.decode(relais.bodyBytes)) as Map<String, Object?>, 'semaine': '2026-W41', 'debut_plan': semaineVide('2026-W41')['debut_plan']});
    }

    await tester.pumpWidget(
      BatchApp(
        client: MockClient(
          (r) async => switch ('${r.method} ${r.url.path}') {
            'GET /semaines/2026-W40' => json(semaineAvecCourses()),
            final route when !route.startsWith('GET') && route.contains('2026-W41') => versW41(r),
            _ => relayer(serveur, r),
          },
        ),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Modifier la sélection'), findsOneWidget);

    await tester.tap(find.byTooltip('Semaine suivante'));
    await tester.pumpAndSettle();
    expect(find.text('Semaine du 5 oct.'), findsOneWidget);
    // la suivante de l'active, pas au-delà
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, LucideIcons.chevronRight)).onPressed, isNull);

    await toutesNosRecettes(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dinde tomate'));
    await tester.pumpAndSettle();
    expect(calls, contains('PUT /semaines/2026-W41/recettes/r1'));
    ScaffoldMessenger.of(tester.element(find.byType(NavigationBar))).hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Valider la semaine'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Valider la semaine'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(calls, contains('POST /semaines/2026-W41/plan'));
    // la session en cours n'est pas finie : la semaine 41 reste affichée, la 40 reste l'active
    expect(find.text('Semaine du 5 oct.'), findsOneWidget);
    expect(find.text('Modifier la sélection'), findsOneWidget);

    await tester.tap(find.text('Courses').last);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Semaine du 28 sept.'), findsOneWidget);
    await tester.tap(find.text('Semaine du 5 oct.'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Semaine du 5 oct.')).selected, isTrue);
  });
}
