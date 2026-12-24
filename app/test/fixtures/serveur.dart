import 'dart:convert';
import 'dart:io';

import 'package:batch_cooking/core/pictos.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'etapes.dart';
import 'foyer.dart';
import 'semaines.dart';

// une requête reçue par un MockClient est déjà finalisée : on en envoie une copie au faux serveur
Future<http.Response> relayer(MockClient serveur, http.Request r) async =>
    http.Response.fromStream(await serveur.send(http.Request(r.method, r.url)..headers.addAll(r.headers)..body = r.body));

http.Response json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

// GET /reference du vrai serveur, gardé identique par server/referentiel.test.ts
final referentielFixture = jsonDecode(File('test/fixtures/referentiel.json').readAsStringSync()) as Map<String, dynamic>;

// Le serveur du contrat, en mémoire : il garde le foyer, ses personnes et ses réglages d'une requête à l'autre.
// [corps] reçoit chaque requête qui n'est pas un GET : {'PUT /membres/m3': {...}}.
MockClient fakeServer(
  List<String> calls, {
  bool withWeek = false,
  String statut = 'prete',
  List<Map<String, Object?>>? orchestree,
  Map<String, dynamic>? moi,
  List<Map<String, Object?>>? corps,
  DateTime? today,
  List<Map<String, Object?>>? etiquettes,
  num facteur = 1,
}) {
  var choisies = 0;
  // le soir où r1 est cuisinée : absent de la requête, le serveur garde le sien
  int? jour;
  // la dépense notée de la semaine, relue avec elle
  num? depense;
  final calibrage = {'facteur': facteur, 'semaines': facteur == 1 ? 0 : 3};
  var etat = moi ?? moiFixture();
  var moiId = 'm1';
  final maintenant = today ?? DateTime.now();
  final minuteurs = <Map<String, Object?>>[];
  final session = orchestree ?? <Map<String, Object?>>[
    etape([
      ['Cuire la sauce tomate ', mesure(15, 'min'), '.'],
    ], min: 20, pour: ['dinde'], minuteurs: [15]),
    etape([
      ['Cuire la dinde.'],
    ], min: 20, pour: ['dinde']),
    etape([
      ['Laver la salade.'],
    ], pour: ['salade']),
  ];
  List<Map<String, dynamic>> membres() => (etat['membres'] as List).cast<Map<String, dynamic>>();
  Map<String, dynamic>? membre(Object? id) => membres().where((m) => m['id'] == id).firstOrNull;
  Map<String, dynamic> ajouter(String nom, {bool telephone = false, Map<String, dynamic>? profil}) {
    final m = personne('m${membres().length + 1}', nom, telephone: telephone, profil: profil ?? const {});
    membres().add(m);
    return m;
  }

  String code(Object? saisi) => '$saisi'.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  return MockClient((request) async {
    final route = '${request.method} ${request.url.path}';
    calls.add(route);
    final body = request.body.isEmpty ? null : jsonDecode(request.body);
    if (request.method != 'GET') corps?.add({route: body});
    if (route == 'GET /reference') return json(referentielFixture);
    final step = RegExp(r'^/semaines/2026-W40/session/(\d+)$').firstMatch(request.url.path);
    if (request.method == 'PATCH' && step != null) {
      final e = session[int.parse(step[1]!) - 1];
      if (body['fait'] != null) e['fait'] = body['fait'];
      return json({'session': session});
    }
    if (request.method == 'POST' && request.url.path == '/semaines/2026-W40/minuteurs') {
      minuteurs.add({
        'id': 'min${minuteurs.length + 1}',
        'nom': body['nom'],
        'fin': maintenant.add(Duration(milliseconds: ((body['minutes'] as num) * 60000).round())).toIso8601String(),
        'par': membre(moiId)?['nom'],
        'plat': ?body['plat'],
        'etape': ?body['etape'],
      });
      return json({'minuteurs': minuteurs}, 201);
    }
    final minId = RegExp(r'^/semaines/2026-W40/minuteurs/([^/]+)$').firstMatch(request.url.path)?[1];
    if (request.method == 'DELETE' && minId != null) {
      final avant = minuteurs.length;
      minuteurs.removeWhere((m) => m['id'] == minId);
      if (minuteurs.length == avant) {
        return json({
          'erreurs': ['minuteur introuvable'],
        }, 404);
      }
      return json({'minuteurs': minuteurs});
    }
    final id = RegExp(r'^/membres/([^/]+)$').firstMatch(request.url.path)?[1];
    if (id != null) {
      final m = membre(id);
      if (request.method == 'DELETE') {
        if (m?['retirable'] != true) return json({'erreurs': ['membre introuvable']}, 404);
        membres().remove(m);
        return http.Response('', 204);
      }
      if (m == null) return json({'erreurs': ['membre introuvable']}, 404);
      if (m['modifiable'] != true) return json({'erreurs': ['tu ne peux modifier que ton profil et ceux des personnes sans téléphone']}, 403);
      for (final k in ['profil', 'preferences']) {
        if (body[k] != null) m[k] = <String, dynamic>{...m[k], ...body[k]};
      }
      if (body['nom'] != null) m['nom'] = body['nom'];
      return json(m);
    }
    return switch (route) {
      'POST /foyers' => () {
        etat = nouveauFoyer([personne('m1', body['membre'])]);
        moiId = 'm1';
        return json({
          'foyer': {'id': 'f1', 'nom': 'Foyer de ${body['membre']}', 'code': 'ABCDEFGH'},
          'membre': {'id': 'm1', 'nom': body['membre']},
          'jeton': 'tok',
        }, 201);
      }(),
      'POST /foyers/personnes' =>
        code(body['code']) == etat['foyer']['code']
            ? json({
                'foyer': {'nom': etat['foyer']['nom']},
                'membres': [
                  for (final m in membres()) {'id': m['id'], 'nom': m['nom'], 'telephone': m['telephone'], 'part': m['profil']['part']},
                ],
              })
            : json({
                'erreurs': ['code d\'invitation inconnu'],
              }, 404),
      'POST /foyers/rejoindre' => () {
        if (code(body['code']) != etat['foyer']['code']) {
          return json({
            'erreurs': ['code d\'invitation inconnu'],
          }, 404);
        }
        final m = body['membre'] != null ? membre(body['membre'])! : ajouter(body['nom']);
        m['telephone'] = true;
        moiId = m['id'];
        return json({
          'foyer': {'id': etat['foyer']['id'], 'nom': etat['foyer']['nom'], 'code': etat['foyer']['code']},
          'membre': {'id': m['id'], 'nom': m['nom']},
          'jeton': 'tok2',
        }, 201);
      }(),
      'GET /moi/espaces' => json({'espaces': <Object>[]}),
      'GET /moi' => json({
        ...etat,
        'membre': {for (final k in ['id', 'nom', 'preferences', 'profil', 'telephone']) k: membre(moiId)![k]},
      }),
      'POST /membres' => json(ajouter(body['nom'], profil: body['profil']), 201),
      'POST /moi/deconnexion' => http.Response('', 204),
      'DELETE /foyer' => http.Response('', 204),
      'POST /moi/assistant' => json({'code': 'K7QF-2MZD', 'expire': '2026-09-26T10:10:00Z'}, 201),
      'DELETE /moi/assistants' => http.Response('', 204),
      'PUT /foyer' => () {
        etat['foyer']['nom'] = '${body['nom']}'.trim();
        return json({'nom': etat['foyer']['nom']});
      }(),
      'PUT /foyer/reglages' => () {
        etat['foyer']['reglages'] = <String, dynamic>{...etat['foyer']['reglages'], ...body};
        return json({'reglages': etat['foyer']['reglages']});
      }(),
      'POST /foyer/code' => () {
        etat['foyer']['code'] = 'NOUVEAU1';
        return json({'code': 'NOUVEAU1'});
      }(),
      'GET /recettes' => json([recette]),
      'GET /catalogue' => json([
        {
          'nom': 'tomate',
          'alias': ['tomates'],
          'unite': 'g',
          'cat': 'legume',
          'prix': 3,
          'rayon': 'Fruits et légumes',
          'placard': false,
          'poids_piece': 150,
          'kcal': 18,
        },
        {
          'nom': 'sriracha',
          'alias': <String>[],
          'unite': 'g',
          'cat': 'condiment',
          'prix': 12,
          'rayon': 'Épicerie du monde',
          'placard': true,
          'poids_piece': null,
          'kcal': null,
          'statut': 'a_valider',
          'candidats': [
            {'code': '11100', 'nom': 'Sauce barbecue, préemballée'},
          ],
        },
      ]),
      'PUT /ingredients/sriracha' => json({'nom': 'sriracha'}),
      'GET /catalogue/correspondances' => json({
        'terme': request.url.queryParameters['terme'],
        'articles':
            const {
              'champignons': ['champignon de Paris', 'shiitaké'],
              'porc': [
                'côte de porc',
                'échine de porc',
                'escalope de porc',
                'filet mignon de porc',
                'lardon fumé',
                'jambon blanc',
                'jambon cru',
                'chair à saucisse',
                'chorizo',
                'petit salé',
                'travers de porc',
              ],
            }[request.url.queryParameters['terme']] ??
            <String>[],
      }),
      // une seule recette au foyer : aucune semaine proposée ne tient
      final r when r.startsWith('POST /semaines/') && r.endsWith('/proposer') => json({
        'erreurs': ['aucune semaine ne tient avec tes recettes et le catalogue : demande des idées à ton assistant'],
      }, 422),
      'GET /decouvrir' => json(<Object>[]),
      // la semaine déjà complète : les J'aime de Découvrir n'ajoutent rien
      final r when r.startsWith('POST /semaines/') && r.endsWith('/completer') => json({...semaineVide(request.url.pathSegments[1]), 'ajoutees': <String>[]}),
      'PUT /semaines/2026-W40/recettes/r1' => json({
        ...semaineVide('2026-W40'),
        'portions': choisies = body['portions'] as int,
        'propositions': [
          {'id': 'p1', 'recette': recette, 'portions': choisies, 'jour': jour = (body as Map).containsKey('jour') ? body['jour'] as int? : jour},
        ],
        'apercu': choisies == 0
            ? null
            : {
                'cout': 112.4,
                'session_min': 95,
                'articles': 3,
                'erreurs': <String>[],
                // le dimanche soir, personne ne dîne au foyer de la fixture
                'alertes': [
                  if (jour == 7) {'code': 'soir', 'bloquante': false, 'texte': 'Dinde tomate : cuisinée dimanche soir, mais personne ne dîne à la maison ce soir-là'},
                ],
              },
        'calibrage': calibrage,
      }),
      'POST /semaines/2026-W40/plan' => json({
        ...semaineVide('2026-W40'),
        'portions': choisies,
        'propositions': [
          {'id': 'p1', 'recette': recette, 'portions': choisies},
        ],
        'apercu': {'cout': 112.4, 'session_min': 95, 'articles': 3, 'erreurs': <String>[]},
        'session_statut': 'prete',
        'menu': {
          'plats': [
            {
              'id': 'r1',
              'nom': 'Dinde tomate',
              'portions': choisies,
              'jours': [1, 2, 4],
              'repas': ['midi', 'midi', 'midi'],
              'frigo_jours': 3,
              'congelable': true,
            },
          ],
          'session': <Object>[],
        },
        // garde de 3 j : le jeudi (jour 4) part au congélateur
        'rapport': {
          'planning': [
            {
              'jour': 1,
              'repas': [
                {'moment': 'midi', 'id': 'r1', 'plat': 'Dinde tomate', 'parts': choisies / 3, 'mangeurs': <String>[], 'congele': false},
              ],
            },
            {
              'jour': 2,
              'repas': [
                {'moment': 'midi', 'id': 'r1', 'plat': 'Dinde tomate', 'parts': choisies / 3, 'mangeurs': <String>[], 'congele': false},
              ],
            },
            {
              'jour': 4,
              'repas': [
                {'moment': 'midi', 'id': 'r1', 'plat': 'Dinde tomate', 'parts': choisies / 3, 'mangeurs': <String>[], 'congele': true},
              ],
            },
          ],
        },
      }),
      'GET /semaines/2026-W40' when withWeek => json({
        ...semaineVide('2026-W40'),
        'portions': 2,
        'session_statut': statut,
        'menu': {
          'plats': [
            {'id': 'dinde', 'nom': 'Dinde tomate', 'portions': 6},
            {'id': 'salade', 'nom': 'Salade grecque', 'portions': 2},
          ],
          'session': session,
        },
        'minuteurs': minuteurs,
        'etiquettes': etiquettes ?? <Object>[],
        'depense_reelle': depense,
      }),
      final r when r.startsWith('PUT /semaines/') && r.endsWith('/depense') => json({'depense_reelle': depense = body['montant']}),
      'GET /progression' => json({
        'mois': '2026-09',
        'objectif': 4,
        'dans_budget': 1,
        'a_renseigner': 1,
        'marge': 12.5,
        'semaines': [
          {'semaine': '2026-W36', 'etat': 'dans_budget', 'budget': 100, 'depense': 87.5},
          {'semaine': '2026-W37', 'etat': 'a_renseigner', 'budget': 100, 'depense': null},
          for (final w in ['2026-W38', '2026-W39']) {'semaine': w, 'etat': 'sans_menu', 'budget': 0, 'depense': null},
        ],
      }),
      final r when r.startsWith('GET /semaines/') => json(semaineVide(request.url.pathSegments[1])),
      _ => json({
        'erreurs': ['introuvable'],
      }, 404),
    };
  });
}

Future<void> accessible(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
}

// la semaine et les recettes viennent des fixtures du lot 2, le reste du faux serveur
Future<void> ouvrirAvec(WidgetTester tester, Map<String, Object?> semaine, {List<Map<String, Object?>>? fiches}) async {
  tester.view.physicalSize = const Size(1200, 6000);
  addTearDown(tester.view.reset);
  FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
  final serveur = fakeServer([]);
  // copies propres à ce test : un PUT mémo ne doit pas fuiter sur les fixtures partagées par les autres tests
  final recettes = fiches ?? [Map<String, Object?>.from(recette), Map<String, Object?>.from(satay)];
  await tester.pumpWidget(
    BatchApp(
      client: MockClient(
        (r) async {
          final memoId = RegExp(r'^/recettes/([^/]+)/memo$').firstMatch(r.url.path)?[1];
          if (r.method == 'PUT' && memoId != null) {
            final body = jsonDecode(r.body) as Map<String, dynamic>;
            recettes.firstWhere((x) => x['id'] == memoId)['memo'] = body['memo'];
            return json(body);
          }
          return switch ('${r.method} ${r.url.path}') {
            'GET /recettes' => json(recettes),
            'GET /semaines/2026-W40' => json(semaine),
            _ => relayer(serveur, r),
          };
        },
      ),
      today: DateTime(2026, 9, 26),
    ),
  );
  await tester.pumpAndSettle();
}

Finder picto(Picto p) => find.byWidgetPredicate((w) => w is PictoImage && w.picto == p);

Finder carte(String nom) => find.ancestor(of: find.text(nom), matching: find.byType(Card));

// les deux actions secondaires d'une carte d'idée partagent un seul bouton (more_vert) : ouvrir son menu, puis choisir l'entrée
Future<void> ouvrirFiche(WidgetTester tester, String nom) async {
  await tester.tap(find.descendant(of: carte(nom), matching: find.byIcon(LucideIcons.ellipsisVertical)));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Voir la recette'));
  await tester.pumpAndSettle();
}

// « Toutes nos recettes » ferme la liste de Semaine : sous la carte de la semaine proposée, elle peut sortir de l'écran
Future<void> toutesNosRecettes(WidgetTester tester) async {
  await tester.scrollUntilVisible(find.text('Toutes nos recettes'), 200, scrollable: find.descendant(of: find.byType(RefreshIndicator), matching: find.byType(Scrollable)).first);
  await tester.ensureVisible(find.text('Toutes nos recettes'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Toutes nos recettes'));
}
