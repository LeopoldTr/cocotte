import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/pictos.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/etapes.dart';
import 'fixtures/foyer.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

Map<String, Object?> service(String moment, String id, String plat, List<String> mangeurs, {bool congele = false}) => {
  'moment': moment,
  'id': id,
  'plat': plat,
  'parts': mangeurs.length,
  'mangeurs': mangeurs,
  'congele': congele,
};

// un plan validé : jour du plan → ses services
Map<String, Object?> planValide(String semaine, int depart, Map<int, List<Map<String, Object?>>> jours) => {
  ...semaineVide(semaine, depart: depart),
  'menu': {
    'plats': [
      {'id': 'poulet', 'nom': 'Poulet rôti et légumes', 'portions': 4},
      {'id': 'dal', 'nom': 'Dal de lentilles corail', 'portions': 2},
      {'id': 'polenta', 'nom': 'Polenta crémeuse aux champignons', 'portions': 2},
    ],
    'non_couverts': <Object>[],
    'decalage': 0,
    'depart': depart,
    'session': [
      etape([
        ['Rôtir le poulet.'],
      ], min: 30, pour: ['poulet'], fait: true),
      etape([
        ['Cuire le dal.'],
      ], min: 20, pour: ['dal']),
    ],
  },
  'rapport': {
    'repartition': <Object>[],
    'planning': [
      for (final MapEntry(key: jour, value: repas) in jours.entries) {'jour': jour, 'repas': repas},
    ],
  },
};

Map<String, dynamic> moiSession(int jourSession) => moiFixture(membres: famille())..['foyer']['reglages']['jour_session'] = jourSession;

// appels : les requêtes reçues hors lecture (PUT, DELETE), pour les vérifier
MockClient serveur(int jourSession, Map<String, Map<String, Object?>> semaines, {int depart = 1, List<String>? appels}) => MockClient((request) async {
  final path = request.url.path;
  if (request.method == 'PUT' || request.method == 'DELETE') appels?.add('${request.method} $path ${request.body}');
  return switch ('${request.method} $path') {
    'GET /semaines/2026-W44/remplacer/dal' => json([
      {...recette, 'id': 'curry', 'nom': 'Curry de pois chiches', 'cuisine': 'indienne', 'cout_portion': 2.1, 'avis_foyer': null},
    ]),
    final r when r.startsWith('PUT /semaines/2026-W44/plan/plats/') || r.startsWith('DELETE /semaines/2026-W44/plan/plats/') => json(semaines['2026-W44']!),
    'GET /moi' => json(moiSession(jourSession)),
    'GET /recettes' => json([
      {...recette, 'id': 'poulet', 'nom': 'Poulet rôti et légumes'},
    ]),
    'GET /catalogue' => json(<Object>[]),
    final r when r.startsWith('GET /semaines/') =>
      json(semaines[request.url.pathSegments[1]] ?? semaineVide(request.url.pathSegments[1], depart: depart)),
    _ => json({
      'erreurs': ['introuvable'],
    }, 404),
  };
});

// session le mardi : le plan de la semaine 44 va du mercredi 28 octobre au mardi 3 novembre
final mardi = planValide('2026-W44', 3, {
  1: [service('midi', 'poulet', 'Poulet rôti et légumes', ['karim']), service('soir', 'dal', 'Dal de lentilles corail', ['ines'])],
  2: [service('soir', 'polenta', 'Polenta crémeuse aux champignons', ['karim', 'ines'], congele: true)],
  6: [service('midi', 'poulet', 'Poulet rôti et légumes', ['yanis'])],
});

// session le samedi : la semaine 42 va du dimanche 11 au samedi 17, la 43 du dimanche 18 au samedi 24
final samedi42 = planValide('2026-W42', 7, {
  7: [service('soir', 'dal', 'Dal de lentilles corail', ['ines'])],
});
final samedi43 = planValide('2026-W43', 7, {
  1: [service('midi', 'poulet', 'Poulet rôti et légumes', ['karim']), service('soir', 'polenta', 'Polenta crémeuse aux champignons', ['ines'], congele: true)],
  5: [service('soir', 'dal', 'Dal de lentilles corail', ['karim', 'ines'])],
});

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> ouvrir(WidgetTester tester, MockClient client, DateTime today) async {
    tester.view.physicalSize = const Size(1200, 4000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(BatchApp(client: client, today: today));
    await tester.pumpAndSettle();
  }

  Finder puce(String debut) => find.bySemanticsLabel(RegExp('^$debut')).first;

  testWidgets('a tuesday session: the day strip starts on wednesday with real dates, and meals follow the real weekdays', (tester) async {
    // lundi 26 : la session est demain, le plan pas encore commencé
    await ouvrir(tester, serveur(2, {'2026-W44': mardi}, depart: 3), DateTime(2026, 10, 26, 10));
    expect(find.text('Semaine du 28 oct.'), findsOneWidget);
    final ordre = ['Mercredi 28', 'Jeudi 29', 'Vendredi 30', 'Samedi 31', 'Dimanche 1 nov', 'Lundi 2', 'Mardi 3'];
    final x = [for (final j in ordre) tester.getCenter(puce(j)).dx];
    expect(x, [...x]..sort());
    // ouvert sur le jour 1, mercredi, avec ses plats ; le soir, la polenta de jeudi sort du congélateur
    expect(find.text('Mercredi 28 oct.'), findsOneWidget);
    expect(find.textContaining('Poulet rôti et légumes · 1 portion · Karim'), findsOneWidget);
    expect(find.text('À sortir du congélateur le soir'), findsOneWidget);
    expect(find.byTooltip('Options : Poulet rôti et légumes, mercredi midi'), findsOneWidget);
    // la lunchbox de Yanis est celle du vrai lundi (jour 6), pas du jour 1
    expect(picto(Picto.boite), findsNothing);
    await tester.tap(puce('Lundi 2'));
    await tester.pumpAndSettle();
    expect(find.text('Lundi 2 nov.'), findsOneWidget);
    expect(find.textContaining('Poulet rôti et légumes · 1 portion · Yanis'), findsOneWidget);
    expect(picto(Picto.boite), findsOneWidget);
    // l'échange nomme les jours réels
    await tester.tap(find.byTooltip('Options : Poulet rôti et légumes, lundi midi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Échanger avec un autre repas'));
    await tester.pumpAndSettle();
    expect(find.text('Mercredi soir'), findsOneWidget);
    expect(find.text('Jeudi soir'), findsOneWidget);
  });

  testWidgets('a dish not started yet is replaced or removed from its meal menu; a started one says why it cannot', (tester) async {
    final appels = <String>[];
    await ouvrir(tester, serveur(2, {'2026-W44': mardi}, depart: 3, appels: appels), DateTime(2026, 10, 26, 10));
    // le poulet a une étape cochée : grisé, avec la raison écrite
    await tester.tap(find.byTooltip('Options : Poulet rôti et légumes, mercredi midi'));
    await tester.pumpAndSettle();
    expect(find.text('Déjà commencé en cuisine'), findsNWidgets(2));
    expect(tester.widget<ListTile>(find.ancestor(of: find.text('Remplacer ce plat'), matching: find.byType(ListTile))).enabled, isFalse);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    // le dal pas commencé : remplacé par une alternative, dans le plan validé
    await tester.tap(find.byTooltip('Options : Dal de lentilles corail, mercredi soir'));
    await tester.pumpAndSettle();
    expect(find.text('Pas encore commencé en cuisine'), findsOneWidget);
    await tester.tap(find.text('Remplacer ce plat'));
    await tester.pumpAndSettle();
    expect(find.text('Remplacer Dal de lentilles corail'), findsOneWidget);
    await tester.tap(find.text('Curry de pois chiches'));
    await tester.pumpAndSettle();
    expect(appels, ['PUT /semaines/2026-W44/plan/plats/dal {"par":"curry"}']);
    expect(find.text('Dal de lentilles corail remplacée par Curry de pois chiches'), findsOneWidget);
    // retirer dit la conséquence avant, puis appelle l'API
    await tester.tap(find.byTooltip('Options : Dal de lentilles corail, mercredi soir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retirer de la semaine'));
    await tester.pumpAndSettle();
    expect(find.text('Retirer Dal de lentilles corail ?'), findsOneWidget);
    await tester.tap(find.text('Retirer'));
    await tester.pumpAndSettle();
    expect(appels.last, 'DELETE /semaines/2026-W44/plan/plats/dal ');
    expect(find.text('Dal de lentilles corail retiré de la semaine'), findsOneWidget);
  });

  test('a tuesday session: reminders the evening before the session, the eve of a frozen meal, and 2 days before the next session', () {
    final s = AppState(Api(), espace: 'e1', onLogout: () {}, today: DateTime(2026, 10, 26, 10))
      ..me = moiSession(2)
      ..semaine = '2026-W44'
      ..week = mardi;
    expect(s.rappelsAVenir.map((r) => (r.$1, r.$2)), [
      (DateTime(2026, 10, 26, 19), 'Demain, batch : les courses sont faites ?'),
      (DateTime(2026, 10, 28, 19), 'À sortir du congélateur ce soir'),
      (DateTime(2026, 11, 1, 18), 'Choisis le menu de la semaine prochaine'),
    ]);
    expect(s.rappelsAVenir.first.$3, 'La session de cuisine est prévue mardi.');
  });

  testWidgets('a saturday session: on sunday, today is plan day 1 with its meals', (tester) async {
    await ouvrir(tester, serveur(6, {'2026-W42': samedi42, '2026-W43': samedi43}, depart: 7), DateTime(2026, 10, 18, 10));
    expect(find.text('Semaine du 18 oct.'), findsOneWidget);
    expect(find.text('Aujourd\'hui'), findsOneWidget);
    expect(find.text('Dimanche 18 oct.'), findsOneWidget);
    expect(tester.getSemantics(puce('Dimanche 18.*aujourd')), isSemantics(isSelected: true, isButton: true));
    expect(find.textContaining('Poulet rôti et légumes · 1 portion · Karim'), findsOneWidget);
    expect(find.textContaining('Polenta crémeuse aux champignons · 1 portion · Inès'), findsOneWidget);
  });

  testWidgets('a saturday session: from thursday the next plan is chosen, and today still reads the running one', (tester) async {
    await ouvrir(tester, serveur(6, {'2026-W42': samedi42, '2026-W43': samedi43}, depart: 7), DateTime(2026, 10, 22, 10));
    // jeudi 22 : la session de samedi prépare la semaine 44, du dimanche 25 au samedi 31
    expect(find.text('Semaine du 25 oct.'), findsOneWidget);
    expect(find.text('Aujourd\'hui · jeudi'), findsOneWidget);
    expect(find.text('Dal de lentilles corail (Karim, Inès)'), findsOneWidget);
  });

  testWidgets('today, the dinner of a recipe cooked on its own evening says it is to cook tonight', (tester) async {
    final menu = samedi43['menu']! as Map<String, Object?>;
    final plats = [for (final p in (menu['plats']! as List).cast<Map<String, Object?>>()) {...p, if (p['id'] == 'dal') 'jour_cuisson': 5}];
    final soir43 = {...samedi43, 'menu': {...menu, 'plats': plats}};
    await ouvrir(tester, serveur(6, {'2026-W42': samedi42, '2026-W43': soir43}, depart: 7), DateTime(2026, 10, 22, 10));
    expect(find.text('Dal de lentilles corail (Karim, Inès)'), findsOneWidget);
    expect(find.text('Soir · à cuisiner ce soir'), findsOneWidget);
  });

  testWidgets('on next week, the today card stays with the active week', (tester) async {
    await ouvrir(tester, serveur(6, {'2026-W42': samedi42, '2026-W43': samedi43}, depart: 7), DateTime(2026, 10, 22, 10));
    await tester.tap(find.byTooltip('Semaine suivante'));
    await tester.pumpAndSettle();
    expect(find.text('Semaine du 1 nov.'), findsOneWidget);
    expect(find.text('Aujourd\'hui · jeudi'), findsNothing);
    expect(find.text('Dal de lentilles corail (Karim, Inès)'), findsNothing);
    await tester.tap(find.byTooltip('Semaine précédente'));
    await tester.pumpAndSettle();
    expect(find.text('Aujourd\'hui · jeudi'), findsOneWidget);
  });

  test('a saturday session: a date reads the plan that contains it, across the two loaded weeks', () {
    final s = AppState(Api(), espace: 'e1', onLogout: () {}, today: DateTime(2026, 10, 17, 10))
      ..me = moiSession(6)
      ..semaine = '2026-W43'
      ..week = samedi43
      ..semainePassee = samedi42;
    expect(s.repas(DateTime(2026, 10, 18), 'midi').single.plat, 'Poulet rôti et légumes');
    expect(s.repas(DateTime(2026, 10, 17), 'soir').single.plat, 'Dal de lentilles corail');
    expect(s.repas(DateTime(2026, 10, 19), 'midi'), isEmpty);
    // samedi soir, jour de session : la polenta de dimanche soir sort du congélateur
    expect(s.aSortir(DateTime(2026, 10, 17)).single.plat, 'Polenta crémeuse aux champignons');
    expect(s.menuDu(DateTime(2026, 10, 24)), samedi43['menu']);
  });

  testWidgets('the session day is any of the 7 days, as short chips read in full', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer([], corps: corps), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await toucherDansFoyer(tester, find.text('Organisation'));
    await tester.pumpAndSettle();
    // trois rangées de jours : la session, les jours sans le plan, les courses
    for (final jour in ['Lun.', 'Mar.', 'Mer.', 'Jeu.', 'Ven.', 'Sam.', 'Dim.']) {
      expect(find.text(jour), findsNWidgets(3));
    }
    expect(find.descendant(of: find.byKey(const ValueKey('choix-jour-session-mardi')), matching: find.bySemanticsLabel('Mardi')), findsOneWidget);
    expect(find.text('Les repas préparés vont du lundi au dimanche suivant.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('choix-jour-session-mardi')));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /foyer/reglages': {'jour_session': 2},
    });
    expect(find.text('Les repas préparés vont du mercredi au mardi suivant.'), findsOneWidget);
    await accessible(tester);
  });
}
