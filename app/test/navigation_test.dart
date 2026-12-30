import 'dart:convert';

import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/cache.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/foyer.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  test('today, tonight and the reminders come from the validated menu', () {
    // mardi de la semaine 40 ; garde 3 j : le repas du jeudi (jour 4) part au congélateur, calculé par bc.ts dans rapport.planning
    final s = AppState(Api(), espace: 'e1', onLogout: () {}, today: DateTime(2026, 9, 29, 10))
      ..week = {
        'semaine': '2026-W40',
        'menu': {'plats': []},
        'rapport': {
          'planning': [
            {
              'jour': 2,
              'repas': [
                {'moment': 'midi', 'id': 'r1', 'plat': 'Dal', 'parts': 1, 'mangeurs': [], 'congele': false},
                {'moment': 'soir', 'id': 'r1', 'plat': 'Dal', 'parts': 1, 'mangeurs': [], 'congele': false},
              ],
            },
            {
              'jour': 3,
              'repas': [
                {'moment': 'midi', 'id': 'r1', 'plat': 'Dal', 'parts': 1, 'mangeurs': [], 'congele': false},
              ],
            },
            {
              'jour': 4,
              'repas': [
                {'moment': 'midi', 'id': 'r1', 'plat': 'Dal', 'parts': 1, 'mangeurs': [], 'congele': true},
                {'moment': 'soir', 'id': 'r2', 'plat': 'Polenta', 'parts': 2, 'mangeurs': [], 'congele': true},
              ],
            },
          ],
        },
      };
    expect(s.repas(DateTime(2026, 9, 29), 'soir').single.plat, 'Dal');
    expect(s.repas(DateTime(2026, 10, 1), 'soir').single.plat, 'Polenta');
    expect(s.aSortir(DateTime(2026, 9, 29)), isEmpty);
    expect(s.aSortir(DateTime(2026, 9, 30)).map((srv) => srv.parts), [1, 2]);
    // le midi et le soir du lendemain sortent tous deux : un seul rappel, qui nomme les deux plats
    expect(s.rappelsAVenir.map((r) => (r.$1, r.$2)), [
      (DateTime(2026, 9, 30, 19), 'À sortir du congélateur ce soir'),
      (DateTime(2026, 10, 2, 18), 'Choisis le menu de la semaine prochaine'),
    ]);
    expect(s.rappelsAVenir.first.$3, 'Dal (1 portion, demain midi) · Polenta (2 portions, demain soir) : au frigo ce soir, pour décongeler.');
  });

  Map<String, Object?> semaineW39() => {
    ...semaineVide('2026-W39'),
    'menu': {
      'plats': [
        {'id': 'r1', 'nom': 'Dinde tomate', 'portions': 4, 'jours': [1], 'repas': ['midi'], 'frigo_jours': 3, 'congelable': true},
      ],
      'session': <Object>[],
    },
  };

  testWidgets('leaving a change with the Android back gives the server back the portions of the validated menu', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final serveur = fakeServer([]);
    final envois = <int>[];
    Map<String, Object?> semaine(int portions) => {
      ...semaineAvecCourses(),
      'propositions': [
        {'id': 'p1', 'recette': recette, 'portions': portions, 'jour': null},
        {'id': 'p9', 'recette': {...recette, 'id': 'r9', 'nom': 'Plat retiré'}, 'portions': 0, 'jour': null},
      ],
      'menu': {
        'plats': [
          // retiré après avoir été mangé : annuler ne le remet pas dans la sélection
          {'id': 'r9', 'nom': 'Plat retiré', 'portions': 4, 'jours': [1], 'repas': ['soir'], 'frigo_jours': 2, 'congelable': true, 'retire': true},
          {'id': 'r1', 'nom': 'Dinde tomate', 'portions': 4, 'jours': [1, 2], 'repas': ['midi', 'soir'], 'frigo_jours': 2, 'congelable': true},
        ],
        'session': <Object>[],
      },
    };
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async {
          switch ('${r.method} ${r.url.path}') {
            case 'GET /semaines/2026-W40':
              return json(semaine(envois.lastOrNull ?? 4));
            case 'PUT /semaines/2026-W40/recettes/r1':
              envois.add((jsonDecode(r.body) as Map)['portions'] as int);
              return json(semaine(envois.last));
            case 'PUT /semaines/2026-W40/recettes/r9':
              fail('le plat retiré revient');
          }
          return relayer(serveur, r);
        }),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Modifier la sélection'));
    await tester.tap(find.text('Modifier la sélection'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ajouter des portions : Dinde tomate'));
    await tester.pumpAndSettle();
    expect(envois, [greaterThan(4)]);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(envois.last, 4);
    expect(find.text('Modifier la sélection'), findsOneWidget);
  });

  testWidgets('‹ › reads a past week without selection, lets you rate its dishes, and Revenir restores the current week', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final serveur = fakeServer([]);
    final corps = <Map<String, Object?>>[];
    final notes = <Map<String, Object?>>[];
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async {
          final route = '${r.method} ${r.url.path}';
          if (route == 'PUT /recettes/r1/note') {
            corps.add({route: jsonDecode(r.body)});
            notes.add({'membre': 'Alex', ...jsonDecode(r.body) as Map<String, Object?>});
            return json({'id': 'r1'});
          }
          return switch (route) {
            'GET /recettes' => json([{...recette, 'notes': notes}]),
            'GET /semaines/2026-W40' => json(semaineAvecCourses()),
            'GET /semaines/2026-W39' => json(semaineW39()),
            _ => relayer(serveur, r),
          };
        }),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Modifier la sélection'), findsOneWidget);

    await tester.tap(find.byTooltip('Semaine précédente'));
    await tester.pumpAndSettle();
    expect(find.text('Semaine du 21 sept.'), findsOneWidget);
    expect(find.text('Modifier la sélection'), findsNothing);
    expect(find.text('Revenir à cette semaine'), findsOneWidget);
    expect(find.text('Nos plats'), findsOneWidget);
    expect(find.text('Lundi'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('aime-r1')));
    await tester.pumpAndSettle();
    expect(corps, [
      {
        'PUT /recettes/r1/note': {'semaine': '2026-W39', 'note': 'top'},
      },
    ]);
    // la note posée reste visible : le mot est retenu
    expect(tester.getSemantics(find.byKey(const ValueKey('aime-r1'))), isSemantics(label: 'Aimé : Dinde tomate', isChecked: true));

    await tester.tap(find.byTooltip('Semaine suivante'));
    await tester.pumpAndSettle();
    expect(find.text('Modifier la sélection'), findsOneWidget);

    await tester.tap(find.byTooltip('Semaine précédente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revenir à cette semaine'));
    await tester.pumpAndSettle();
    expect(find.text('Modifier la sélection'), findsOneWidget);
  });

  testWidgets('without network, the last loaded week and its shopping list stay readable', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({
      'cache-recettes': jsonEncode({
        'version': versionCache,
        'donnees': [recette],
      }),
      'cache': jsonEncode({
        'version': versionCache,
        'donnees': {
          'le': DateTime(2026, 9, 26, 10, 42).toIso8601String(),
          'me': moiFixture(),
          'semainePassee': null,
          'week': {
            ...semaineVide('2026-W40'),
            'menu': {
              'plats': [
                {'id': 'r1', 'nom': 'Dinde tomate', 'portions': 2, 'jours': [1, 1], 'repas': ['midi', 'soir'], 'frigo_jours': 3, 'congelable': true},
              ],
              'session': <Object>[],
            },
            'rapport': {
              'paid': 3.2,
              'courses': [
                {'nom': 'tomate', 'rayon': 'Fruits et légumes', 'achat': '1 kg', 'cout': 3.2},
              ],
              'placard': <Object>[],
              'repartition': <Object>[],
            },
          },
        },
      }),
    });
    await tester.pumpWidget(BatchApp(client: MockClient((_) async => throw http.ClientException('hors ligne')), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(find.text('Ce que tu vois date de samedi, 10\u00a0h\u00a042.'), findsOneWidget);
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
    // au magasin, on peut continuer à cocher
    expect(find.text('Coche quand même : tout partira au retour.').hitTestable(), findsOneWidget);
    expect(find.text('Encore\n1 article'), findsOneWidget);
    expect(find.text('tomate'), findsOneWidget);
  });

  testWidgets('a week already started without a menu is skipped: a new household plans the next one', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    // mercredi de la semaine 40, dont la session (dimanche 27) est passée
    await tester.pumpWidget(BatchApp(client: fakeServer(calls, today: DateTime(2026, 9, 30)), today: DateTime(2026, 9, 30)));
    await tester.pumpAndSettle();
    expect(calls, contains('GET /semaines/2026-W41'));
    expect(find.text('Semaine du 5 oct.'), findsOneWidget);
  });

  testWidgets('a week already started with its menu stays the one shown', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls, withWeek: true, today: DateTime(2026, 9, 30)), today: DateTime(2026, 9, 30)));
    await tester.pumpAndSettle();
    expect(find.text('Semaine du 28 sept.'), findsOneWidget);
  });
}
