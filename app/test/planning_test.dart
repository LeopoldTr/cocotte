
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/etapes.dart';
import 'fixtures/foyer.dart';
import 'fixtures/semaines.dart';
import 'fixtures/plan.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  group('lot 3 — planning repas par repas', semainePlanningTests);
}

// le menu validé d'une famille : lundi couvert (Poulet pour Karim/Yanis, Dal pour Inès), mardi midi non couvert,
// jeudi congelé (garde 2 j, poisson simulé par un frigo_jours court) — sert « Ma semaine », aSortir et les rappels.
Map<String, Object?> semaineFamille({bool foyerChange = false, List<Map<String, Object?>>? session}) => {
  ...semaineVide('2026-W40'),
  'portions': 11,
  'pas': 1,
  'foyer_change': foyerChange,
  'menu': {
    'plats': [
      {
        'id': 'poulet',
        'nom': 'Poulet rôti et légumes',
        'portions': 6,
        'jours': [1, 1],
        'repas': ['midi', 'soir'],
        'parts': [1.5, 1.5],
        'mangeurs': [
          ['karim', 'yanis'],
          ['karim', 'yanis'],
        ],
        'froid': false,
        'frigo_jours': 3,
        'congelable': true,
      },
      {
        'id': 'dal',
        'nom': 'Dal de lentilles corail',
        'portions': 2,
        'jours': [1, 1],
        'repas': ['midi', 'soir'],
        'parts': [1, 1],
        'mangeurs': [
          ['ines'],
          ['ines'],
        ],
        'froid': false,
        'frigo_jours': 3,
        'congelable': true,
      },
      {
        'id': 'polenta',
        'nom': 'Polenta crémeuse aux champignons',
        'portions': 4,
        'jours': [4, 4],
        'repas': ['midi', 'soir'],
        'parts': [2, 2],
        'mangeurs': [
          ['karim', 'ines'],
          ['karim', 'ines'],
        ],
        'froid': false,
        'frigo_jours': 2,
        'congelable': true,
      },
    ],
    'non_couverts': [
      {
        'jour': 2,
        'moment': 'midi',
        'mangeurs': ['yanis', 'ines'],
      },
    ],
    'decalage': 0,
    'session':
        session ??
        [
          etape([
            ['Rôtir le poulet.'],
          ], min: 30, pour: ['poulet']),
        ],
  },
  'rapport': {
    'repartition': <Object>[],
    'planning': [
      {
        'jour': 1,
        'repas': [
          {
            'moment': 'midi',
            'id': 'poulet',
            'plat': 'Poulet rôti et légumes',
            'parts': 1.5,
            'mangeurs': ['karim', 'yanis'],
            'congele': false,
          },
          {'moment': 'midi', 'id': 'dal', 'plat': 'Dal de lentilles corail', 'parts': 1, 'mangeurs': ['ines'], 'congele': false},
          {
            'moment': 'soir',
            'id': 'poulet',
            'plat': 'Poulet rôti et légumes',
            'parts': 1.5,
            'mangeurs': ['karim', 'yanis'],
            'congele': false,
          },
          {'moment': 'soir', 'id': 'dal', 'plat': 'Dal de lentilles corail', 'parts': 1, 'mangeurs': ['ines'], 'congele': false},
        ],
      },
      {
        'jour': 4,
        'repas': [
          {
            'moment': 'midi',
            'id': 'polenta',
            'plat': 'Polenta crémeuse aux champignons',
            'parts': 2,
            'mangeurs': ['karim', 'ines'],
            'congele': true,
          },
          {
            'moment': 'soir',
            'id': 'polenta',
            'plat': 'Polenta crémeuse aux champignons',
            'parts': 2,
            'mangeurs': ['karim', 'ines'],
            'congele': true,
          },
        ],
      },
    ],
  },
};

void semainePlanningTests() {
  // samedi, avant le lundi de la semaine 40 : aucun jour n'est passé
  final today = DateTime(2026, 9, 26);
  MockClient familleServer({bool foyerChange = false, bool inchange = false, List<Map<String, Object?>>? session, List<String>? calls}) =>
      MockClient((request) async {
        calls?.add('${request.method} ${request.url.path}${request.method == 'PATCH' ? ' ${request.body}' : ''}');
        final path = request.url.path;
        return switch ('${request.method} $path') {
          'PATCH /semaines/2026-W40/plan' when request.body.contains('"b":{"jour":1,"moment":"midi"}') => json({
            'erreurs': ['jeudi soir et lundi midi ne réunissent pas les mêmes personnes'],
          }, 400),
          'PATCH /semaines/2026-W40/plan' => json(semaineFamille()),
          'GET /moi' => json(moiFixture(membres: famille())),
          // le poulet est dans la bibliothèque : sa ligne s'ouvre, le dal non
          'GET /recettes' => json([
            {...recette, 'id': 'poulet', 'nom': 'Poulet rôti et légumes'},
          ]),
          'GET /catalogue' => json(<Object>[]),
          'POST /semaines/2026-W40/plan' => json({...semaineFamille(session: session), if (inchange) 'inchange': true}),
          'GET /semaines/2026-W40' => json(semaineFamille(foyerChange: foyerChange, session: session)),
          final r when r.startsWith('GET /semaines/') => json(semaineVide(request.url.pathSegments[1])),
          _ => json({
            'erreurs': ['introuvable'],
          }, 404),
        };
      });

  testWidgets('Ma semaine shows a family and a vegetarian, the non-covered slot and the frozen flag', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    await tester.pumpWidget(BatchApp(client: familleServer(), today: today));
    await tester.pumpAndSettle();
    // lundi midi : Karim et Yanis mangent le poulet, Inès le dal — chacun sur sa ligne
    await ouvrirLeJour(tester, 'lundi');
    expect(find.text('1,5 portions, Karim, Yanis'), findsNWidgets(2));
    // une ligne de plat s'annonce comme bouton : un toucher ouvre la recette
    expect(tester.getSemantics(find.text('Poulet rôti et légumes').first), isSemantics(isButton: true, hasTapAction: true, identifier: 'repas-lundi-midi'));
    expect(find.text('1 portion, Inès'), findsNWidgets(2));
    // Yanis part avec sa lunchbox le lundi midi
    expect(find.textContaining('À emporter : '), findsWidgets);
    // mardi midi : rien de prévu pour Yanis et Inès
    await retourSemaine(tester);
    expect(find.text('midi, rien pour Yanis, Inès'), findsOneWidget);
    await ouvrirLeJour(tester, 'mardi');
    expect(find.textContaining('Mardi midi : rien de prévu pour Yanis, Inès'), findsOneWidget);
    // jeudi : la polenta (garde courte) sort du congélateur, et mercredi soir le rappelle
    await ouvrirLeJour(tester, 'mercredi');
    expect(find.text('À sortir du congélateur le soir'), findsOneWidget);
    expect(find.textContaining('polenta crémeuse aux champignons, pour demain'), findsNWidgets(2));
    await ouvrirLeJour(tester, 'jeudi');
    expect(find.text('Au congélateur'), findsNWidgets(2));
    await ouvrirLeJour(tester, 'lundi');
    // ouverte depuis un repas de 1,5 portion, la recette montre les 6 portions cuisinées pour la semaine
    await tester.tap(find.text('Poulet rôti et légumes').first);
    await tester.pumpAndSettle();
    expect(find.text('6 portions'), findsOneWidget);
    expect(find.text('Les portions prévues au menu.'), findsOneWidget);
  });

  testWidgets('a planned meal has a menu: its recipe, or swapping it with another meal, with the refusal in French', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(client: familleServer(calls: calls), today: today));
    await tester.pumpAndSettle();
    await ouvrirLeJour(tester, 'jeudi');
    await tester.tap(find.bySemanticsLabel('Options : Polenta crémeuse aux champignons, jeudi midi'));
    await tester.pumpAndSettle();
    expect(find.text('Jeudi midi'), findsOneWidget);
    await tester.tap(find.text('Échanger avec un autre repas'));
    await tester.pumpAndSettle();
    // lundi soir : les deux plats du repas ; ni le repas lui-même ni un mardi midi sans plat
    expect(find.text('Poulet rôti et légumes, Dal de lentilles corail'), findsNWidgets(2));
    expect(find.text('Mardi midi'), findsNothing);
    await tester.tap(find.text('Lundi soir'));
    await tester.pumpAndSettle();
    expect(calls, contains('PATCH /semaines/2026-W40/plan {"a":{"jour":4,"moment":"midi"},"b":{"jour":1,"moment":"soir"}}'));
    expect(find.text('Jeudi midi et lundi soir échangés'), findsOneWidget);

    // la fiche, depuis le même menu
    await ouvrirLeJour(tester, 'lundi');
    await tester.tap(find.bySemanticsLabel('Options : Poulet rôti et légumes, lundi midi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voir la recette'));
    await tester.pumpAndSettle();
    expect(find.text('6 portions'), findsOneWidget);
  });

  testWidgets('a refused swap shows the server reason', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    await tester.pumpWidget(BatchApp(client: familleServer(), today: today));
    await tester.pumpAndSettle();
    await ouvrirLeJour(tester, 'jeudi');
    await tester.tap(find.bySemanticsLabel('Options : Polenta crémeuse aux champignons, jeudi soir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Échanger avec un autre repas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lundi midi'));
    await tester.pumpAndSettle();
    expect(find.text('jeudi soir et lundi midi ne réunissent pas les mêmes personnes'), findsOneWidget);
    expect(find.textContaining('échangés'), findsNothing);
  });

  testWidgets('a past meal offers no menu and is never a swap target', (tester) async {
    tester.view.physicalSize = const Size(1200, 8000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    // mercredi : lundi est passé
    await tester.pumpWidget(BatchApp(client: familleServer(), today: DateTime(2026, 9, 30)));
    await tester.pumpAndSettle();
    await ouvrirLeJour(tester, 'lundi');
    expect(find.text('1,5 portions, Karim, Yanis'), findsNWidgets(2));
    expect(find.bySemanticsLabel('Options : Poulet rôti et légumes, lundi midi'), findsNothing);
    await ouvrirLeJour(tester, 'jeudi');
    await tester.tap(find.bySemanticsLabel('Options : Polenta crémeuse aux champignons, jeudi midi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Échanger avec un autre repas'));
    await tester.pumpAndSettle();
    expect(find.text('Jeudi soir'), findsOneWidget);
    expect(find.text('Lundi soir'), findsNothing);
  });

  testWidgets('the validated week shows every day, today in large, and a day page swiped day by day', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    await tester.pumpWidget(BatchApp(client: familleServer(), today: DateTime(2026, 9, 30)));
    await tester.pumpAndSettle();
    // lundi et mardi sont passés : regroupés, encore ouvrables
    expect(find.text('Déjà mangé'), findsOneWidget);
    expect(tester.getSemantics(find.byKey(const ValueKey('jour-lundi'))), isSemantics(isButton: true, hasTapAction: true));
    // mercredi ne sert rien, mais c'est ce soir qu'on sort la polenta de jeudi
    expect(find.text('Ce\u00a0soir, rien de prévu'), findsOneWidget);
    expect(find.text('Ce soir, sors du congélateur : polenta crémeuse.'), findsOneWidget);
    expect(tester.getSemantics(find.byKey(const ValueKey('jour-mercredi'))).label, contains('aujourd\'hui'));
    expect(find.text('Rien de prévu ce jour-là.'), findsNWidgets(3));
    await accessible(tester);

    await ouvrirLeJour(tester, 'mercredi');
    expect(find.text('30\u00a0sept., aujourd\'hui'), findsOneWidget);
    expect(find.text('À sortir du congélateur ce soir'), findsOneWidget);
    await tester.fling(find.byType(ListView).last, const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('1\u00a0oct.'), findsOneWidget);
    expect(find.bySemanticsLabel('Options : Polenta crémeuse aux champignons, jeudi midi'), findsOneWidget);
    // les chevrons font comme le glissé, et s'arrêtent aux bords du plan
    await tester.tap(find.byTooltip('Jour suivant'));
    await tester.pumpAndSettle();
    expect(find.text('Vendredi'), findsOneWidget);
    expect(find.text('Rien de prévu ce jour-là.'), findsOneWidget);
    await accessible(tester);
    await ouvrirLeJour(tester, 'dimanche');
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, LucideIcons.chevronRight).last).onPressed, isNull);
  });

  testWidgets('a foyer change banners the validated week, and recalculating warns about steps already done', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(client: familleServer(foyerChange: true, session: [
      etape([
        ['Rôtir le poulet.'],
      ], min: 30, pour: ['poulet'], fait: true),
    ], calls: calls), today: today));
    await tester.pumpAndSettle();
    expect(find.text('Le foyer a changé depuis la validation'), findsOneWidget);
    await tester.tap(find.text('Recalculer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 étape faite sera réorganisée'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains('POST /semaines/2026-W40/plan')));

    await tester.tap(find.text('Recalculer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recalculer').last);
    await tester.pumpAndSettle();
    expect(calls, contains('POST /semaines/2026-W40/plan'));
  });

  testWidgets('recalculating an unchanged plan says so instead of announcing a new one', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    await tester.pumpWidget(BatchApp(client: familleServer(foyerChange: true, inchange: true), today: today));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recalculer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Rien n\'a changé'), findsOneWidget);
  });

  testWidgets('the selection bar shows how many meals the plan covers', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final recette = {
      'id': 'r1',
      'nom': 'Poulet rôti',
      'cuisine': 'française',
      'cout_portion': 2.5,
      'frigo_jours': 3,
      'congelable': true,
      'froid': false,
      'etapes': <Object>[],
      'notes': <Object>[],
      'ingredients': <Object>[],
    };
    final client = MockClient((request) async {
      final path = request.url.path;
      return switch ('${request.method} $path') {
        'GET /moi' => json(moiFixture()),
        'GET /recettes' => json([recette]),
        'GET /catalogue' => json(<Object>[]),
        'PUT /semaines/2026-W40/recettes/r1' => json({
          ...semaineVide('2026-W40'),
          'pas': 3,
          'propositions': [
            {'id': 'p1', 'recette': recette, 'portions': 6},
          ],
          'apercu': {
            'cout': 15,
            'session_min': 30,
            'articles': 2,
            'erreurs': <Object>[],
            'couverts': {'servis': 8, 'total': 10, 'manquants': <Object>[]},
          },
        }),
        final r when r.startsWith('GET /semaines/') => json(semaineVide(request.url.pathSegments[1])),
        _ => json({
          'erreurs': ['introuvable'],
        }, 404),
      };
    });
    await tester.pumpWidget(BatchApp(client: client, today: today));
    await tester.pumpAndSettle();
    await toutesNosRecettes(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Poulet rôti'));
    await tester.pumpAndSettle();
    expect(find.text('8 repas sur 10'), findsOneWidget);
  });
}
