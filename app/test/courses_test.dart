import 'dart:convert';

import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('a packaged item, in the shopping list and in the cupboard, says which household allergies to check on its label', (tester) async {
    final handle = tester.ensureSemantics();
    await ouvrirAvec(tester, semaineAvecCourses());
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
    // les allergies se disent une fois en haut de la liste ; chaque produit emballé porte une mention courte
    expect(find.text('Allergies du foyer : fruits à coque, arachides. Vérifie l\'étiquette des produits marqués, des traces sont possibles. Le contrôle ne voit pas tout : lis aussi chaque recette.'), findsOneWidget);
    final tahini = find.ancestor(of: find.text('tahini'), matching: find.byType(CheckboxListTile));
    expect(find.descendant(of: tahini, matching: find.text('Étiquette à vérifier')), findsOneWidget);
    // une icône avec le texte, pas seulement une couleur
    expect(find.descendant(of: tahini, matching: find.byIcon(LucideIcons.triangleAlert)), findsOneWidget);
    // la tomate n'a pas d'étiquette
    expect(find.text('Étiquette à vérifier'), findsOneWidget);
    await accessible(tester);

    await tester.tap(find.text('Placard : vérifie que tu en as'));
    await tester.pumpAndSettle();
    expect(find.text('Étiquette à vérifier'), findsNWidgets(2));
    handle.dispose();
  });

  // tomate : cochée par Marie avec le même achat (a_jour) ; tahini : cochée pour un achat différent (plus à jour)
  Map<String, Object?> semaineAvecCoursesPartagees() => {
    ...semaineAvecCourses(),
    'cochees': [
      {'nom': 'tomate', 'achat': '1 kg', 'par': 'Marie', 'acheter': false, 'a_jour': true},
      {'nom': 'tahini', 'achat': '2 pots', 'par': 'Alex', 'acheter': false, 'a_jour': false},
    ],
    'ajouts': [
      {'id': 'a1', 'nom': 'pain', 'par': 'Marie', 'coche': false},
    ],
  };

  testWidgets('a tick is shared between members, and a changed amount since ticking un-ticks it with a note', (tester) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
    final serveur = fakeServer([]);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient(
          (r) async => switch ('${r.method} ${r.url.path}') {
            'GET /recettes' => json([recette, satay]),
            'GET /semaines/2026-W40' => json(semaineAvecCoursesPartagees()),
            _ => relayer(serveur, r),
          },
        ),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
    // tahini : achat différent depuis le cochage (2 pots cochés, 1 pot à acheter maintenant) → plus coché, avec l'écart
    expect(find.widgetWithText(CheckboxListTile, 'tahini'), findsOneWidget);
    expect(find.text('-1 pot depuis la modification'), findsOneWidget);
    // tomate : cochée par une autre personne avec le même achat → dans le panier
    expect(find.text('Dans le panier (1)'), findsOneWidget);
    await tester.tap(find.text('Dans le panier (1)'));
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, 'tomate')).value, isTrue);
    expect(find.text('Coché par Marie'), findsOneWidget);
  });

  testWidgets('in a long list scrolled to the bottom, a ticked item folds away and nothing above it moves', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final base = semaineAvecCourses();
    final semaine = {
      ...base,
      // le panier n'est pas vide : sa carte, déjà là, ne compense pas la ligne qui part
      'cochees': [
        {'nom': 'article 0', 'achat': '1 kg', 'par': 'Alex', 'acheter': false, 'a_jour': true},
      ],
      'rapport': {
        ...base['rapport'] as Map<String, Object?>,
        'courses': [
          for (var i = 0; i < 30; i++)
            {'nom': 'article $i', 'rayon': 'Rayon ${i ~/ 6}', 'besoin': '1 kg', 'achat': '1 kg', 'surplus': false, 'cout': 1, 'verifier': <String>[]},
        ],
      },
    };
    final serveur = fakeServer([]);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient(
          (r) async => switch ('${r.method} ${r.url.path}') {
            'GET /recettes' => json([recette, satay]),
            'GET /semaines/2026-W40' => json(semaine),
            final p when p.startsWith('PUT /semaines/2026-W40/courses/') => json({
              'nom': Uri.decodeComponent(r.url.pathSegments.last),
              'achat': '1 kg',
              'par': 'Alex',
              'acheter': false,
              'coche': true,
            }),
            _ => relayer(serveur, r),
          },
        ),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
    final liste = find.descendant(of: find.byType(RefreshIndicator), matching: find.byType(Scrollable)).first;
    // tout en bas : sans réserve, la liste raccourcie se recalait et tout ce qui est au-dessus sautait
    for (var i = 0; i < 10; i++) {
      await tester.drag(liste, const Offset(0, -1000));
      await tester.pumpAndSettle();
    }
    await tester.pumpAndSettle();
    final dessus = tester.getTopLeft(find.text('article 27'));

    await tester.tap(find.widgetWithText(CheckboxListTile, 'article 28'));
    await tester.pump(const Duration(milliseconds: 100));
    // à mi-repli, l'article coché est encore là, à moitié replié
    expect(find.text('article 28'), findsWidgets);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('article 27')), dessus);
    expect(find.text('Dans le panier (2)'), findsOneWidget);
  });

  testWidgets('ticking an item offline keeps it ticked, shows an offline hint and syncs on retry', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
    final serveur = fakeServer([]);
    var horsLigne = true;
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async {
          final route = '${r.method} ${r.url.path}';
          if (route == 'GET /recettes') return json([recette, satay]);
          if (route == 'GET /semaines/2026-W40') return json(semaineAvecCourses());
          if (route == 'PUT /semaines/2026-W40/courses/tahini') {
            if (horsLigne) throw http.ClientException('hors ligne');
            final body = jsonDecode(r.body);
            corps.add({route: body});
            // la ligne modifiée seulement, pas la semaine entière
            return json({'nom': 'tahini', 'coche': body['coche'], 'acheter': null, 'achat': body['achat'], 'par': 'Alex'});
          }
          return relayer(serveur, r);
        }),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'tahini'));
    await tester.pumpAndSettle();
    // cochée tout de suite (optimiste) : elle passe dans « Dans le panier », qu'il faut déplier pour la voir
    await tester.tap(find.text('Dans le panier (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Hors ligne, sera synchronisé'), findsOneWidget);
    expect(tester.widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, 'tahini')).value, isTrue);
    expect(corps, isEmpty);

    horsLigne = false;
    // la bannière hors ligne a poussé la liste vers le bas
    await tester.ensureVisible(find.text('Réessayer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(corps, [
      {
        'PUT /semaines/2026-W40/courses/tahini': {'coche': true, 'achat': '1 pot'},
      },
    ]);
    expect(find.text('Hors ligne, sera synchronisé'), findsNothing);
  });

  testWidgets('a personal item can be added, ticked into the basket and removed', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
    final serveur = fakeServer([]);
    var ajouts = List<Json>.from(semaineAvecCoursesPartagees()['ajouts'] as List);
    final semaineBase = semaineAvecCoursesPartagees();
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async {
          final route = '${r.method} ${r.url.path}';
          final body = r.body.isEmpty ? null : jsonDecode(r.body);
          if (r.method != 'GET') corps.add({route: body});
          return switch (route) {
            'GET /recettes' => json([recette, satay]),
            'GET /semaines/2026-W40' => json({...semaineBase, 'ajouts': ajouts}),
            'POST /semaines/2026-W40/courses/ajouts' => () {
              final a = {'id': 'a2', 'nom': body['nom'], 'par': 'Alex', 'coche': false};
              ajouts = [...ajouts, a];
              return json(a, 201);
            }(),
            'PATCH /semaines/2026-W40/courses/ajouts/a2' => () {
              final a = {'id': 'a2', 'nom': 'yaourts', 'par': 'Alex', 'coche': body['coche']};
              ajouts = [for (final x in ajouts) if (x['id'] == 'a2') a else x];
              return json(a);
            }(),
            'DELETE /semaines/2026-W40/courses/ajouts/a2' => () {
              ajouts = ajouts.where((a) => a['id'] != 'a2').toList();
              return http.Response('', 204);
            }(),
            _ => relayer(serveur, r),
          };
        }),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Ajouter un article'), 'yaourts');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(corps.last, {
      'POST /semaines/2026-W40/courses/ajouts': {'nom': 'yaourts'},
    });
    expect(find.text('yaourts'), findsOneWidget);

    await tester.tap(find.widgetWithText(CheckboxListTile, 'yaourts'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PATCH /semaines/2026-W40/courses/ajouts/a2': {'coche': true},
    });

    await tester.tap(find.text('Dans le panier (2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'yaourts'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PATCH /semaines/2026-W40/courses/ajouts/a2': {'coche': false},
    });
    await tester.tap(find.byTooltip('Supprimer yaourts'));
    await tester.pumpAndSettle();
    expect(corps.last, {'DELETE /semaines/2026-W40/courses/ajouts/a2': null});
    expect(find.text('yaourts'), findsNothing);
    // la croix est là où les autres lignes ont leur case : un toucher de trop se rattrape
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'POST /semaines/2026-W40/courses/ajouts': {'nom': 'yaourts'},
    });
    expect(find.text('yaourts'), findsOneWidget);
  });

  testWidgets('sharing the list sends what is left to buy, grouped by aisle', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    final partages = <String>[];
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
    final serveur = fakeServer([]);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient(
          (r) async => switch ('${r.method} ${r.url.path}') {
            'GET /recettes' => json([recette, satay]),
            'GET /semaines/2026-W40' => json(semaineAvecCoursesPartagees()),
            _ => relayer(serveur, r),
          },
        ),
        partager: (texte) async => partages.add(texte),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Partager la liste'));
    await tester.pumpAndSettle();
    // tomate est cochée (achat inchangé) : elle ne part pas dans le texte partagé ; tahini (décoché car achat différent) y est
    expect(partages.single, 'Épicerie du monde\n- tahini (1 pot)\n\nPerso\n- pain');
  });

  // le placard porte maintenant son propre coût et sa propre quantité d'achat (lot 5)
  Map<String, Object?> semaineAvecPlacardAchat() => {
    ...semaineAvecCourses(),
    'rapport': {
      ...(semaineAvecCourses()['rapport'] as Json),
      'placard': [
        {'nom': 'cumin', 'rayon': 'Épices', 'quantite': '6 g', 'achat': '9,5 g (~1,5 cs)', 'cout': 0.3, 'acheter': false, 'verifier': <String>[]},
      ],
    },
  };

  testWidgets('ticking a cupboard line as « À acheter » adds it to the total and the count', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
    final serveur = fakeServer([]);
    var placard = List<Json>.from((semaineAvecPlacardAchat()['rapport'] as Json)['placard'] as List);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient(
          (r) async => switch ('${r.method} ${r.url.path}') {
            'GET /recettes' => json([recette, satay]),
            'GET /semaines/2026-W40' => json({
              ...semaineAvecPlacardAchat(),
              'rapport': {...semaineAvecPlacardAchat()['rapport'] as Json, 'placard': placard},
            }),
            'PUT /semaines/2026-W40/courses/cumin' => () {
              final body = jsonDecode(r.body);
              placard = [
                {...placard.first, 'acheter': body['acheter']},
              ];
              return json({'nom': 'cumin', 'coche': false, 'acheter': body['acheter'], 'achat': placard.first['achat'], 'par': null});
            }(),
            _ => relayer(serveur, r),
          },
        ),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
    // tomate (3,2 €) + tahini (3,5 €) : 2 articles, le placard n'est pas encore demandé
    expect(find.text('2 articles à acheter · 6,70 €'), findsOneWidget);

    await tester.tap(find.text('Placard : vérifie que tu en as'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('3 articles à acheter · 7,00 €'), findsOneWidget);
  });
}
