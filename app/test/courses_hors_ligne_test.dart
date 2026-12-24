// Sans réseau, puis au retour : la liste de courses ne bouge pas sous le doigt, un toucher ne coche jamais la ligne voisine.
import 'dart:convert';

import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/bandeaux.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/courses/ligne.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/courses.dart';
import 'fixtures/foyer.dart';
import 'fixtures/goldens.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  // où est chaque article à l'écran
  Map<String, double> places(WidgetTester tester) => {
    for (final e in find.byType(LigneArticle).hitTestable(at: Alignment.topCenter).evaluate()) (e.widget as LigneArticle).nom: tester.getTopLeft(find.byWidget(e.widget)).dy,
  };
  // la bande du bas en couvre certains : on compare ceux qu'on voit aux deux moments
  void memesPlaces(Map<String, double> avant, Map<String, double> apres) {
    final communs = avant.keys.where(apres.containsKey).toList();
    expect(communs, isNotEmpty);
    expect({for (final n in communs) n: apres[n]}, {for (final n in communs) n: avant[n]});
  }

  for (final (nom, taille, texte, vue, enBas) in [
    ('at the top', const Size(360, 1100), 1.0, 'rayon', false),
    ('by recipe', const Size(360, 1100), 1.0, 'recette', false),
    ('in large text', const Size(360, 2400), 2.0, 'rayon', false),
    ('scrolled to the very end', const Size(360, 640), 1.0, 'rayon', true),
  ]) {
    testWidgets('losing then finding the network never moves the shopping list, $nom', (tester) async {
      ecran(tester, taille, texte: texte);
      SharedPreferences.setMockInitialValues({'courses-vue': vue});
      var coupe = true;
      await tester.pumpWidget(BatchApp(client: serveurCourses(coursesPleines(), horsLigne: () => coupe), today: DateTime(2026, 9, 26, 10, 20)));
      await tester.pumpAndSettle();
      await allerAuxCourses(tester);
      final defilement = tester.state<ScrollableState>(find.descendant(of: find.byType(ListView).hitTestable(), matching: find.byType(Scrollable)).first).position;
      if (enBas) {
        defilement.jumpTo(defilement.maxScrollExtent);
        await tester.pumpAndSettle();
      }
      final avant = places(tester);
      final coche = avant.keys.first;
      await tester.tapAt(Offset(180, avant[coche]! + 20));
      await tester.pumpAndSettle();
      expect(find.byType(BandeauCoursesHorsLigne).hitTestable(), findsOneWidget);
      expect(estCoche(tester, coche), isTrue);
      memesPlaces(avant, places(tester));

      // tout en bas sans réseau, puis le réseau revient
      if (enBas) defilement.jumpTo(defilement.maxScrollExtent);
      await tester.pumpAndSettle();
      final pendant = places(tester);
      coupe = false;
      await tester.tap(find.bySemanticsIdentifier('courses-reessayer').hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(BandeauCoursesHorsLigne).hitTestable(), findsNothing);
      memesPlaces(pendant, places(tester));
      expect(tester.takeException(), isNull);

      // revenir sur l'onglet range ce qui est pris
      await tester.tap(find.byKey(const ValueKey('onglet-foyer')));
      await tester.pumpAndSettle();
      await allerAuxCourses(tester);
      expect(places(tester).keys, isNot(contains(coche)));
    });
  }

  Future<void> ouvrir(WidgetTester tester, MockClient client) async {
    ecran(tester, const Size(360, 2400));
    await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 26, 10, 20)));
    await tester.pumpAndSettle();
    await allerAuxCourses(tester);
  }

  Finder nombre(String n) => find.descendant(of: find.byKey(const ValueKey('onglet-courses')), matching: find.text(n));

  // coches parties, dans l'ordre ; [repondre] peut retarder, refuser ou couper
  MockClient compter(List<String> envoyees, Future<http.Response?> Function(String nom) repondre) {
    final serveur = serveurCourses(coursesPleines(pris: const []));
    return MockClient((r) async {
      if (r.method != 'PUT') return relayer(serveur, r);
      final nom = r.url.pathSegments.last;
      final autre = await repondre(nom);
      if (autre != null) return autre;
      envoyees.add(nom);
      return relayer(serveur, r);
    });
  }

  testWidgets('the number on the tab counts ticks still waiting for the network', (tester) async {
    await ouvrir(tester, serveurCourses(coursesPleines(pris: const []), horsLigne: () => true));
    expect(nombre('10'), findsWidgets);
    await tester.tap(ligneDe('épinards frais'));
    await tester.pumpAndSettle();
    expect(nombre('9'), findsWidgets);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('an app started without a network keeps the drawings, and reads the catalogue again once back', (tester) async {
    var coupe = false;
    final serveur = serveurCourses(coursesPleines(pris: const []));
    final client = MockClient((r) async => coupe ? throw http.ClientException('hors ligne') : relayer(serveur, r));
    AppState etat() => AppScope.of(tester.element(find.byType(LigneArticle).first));
    await ouvrir(tester, client);
    coupe = true;
    await tester.pumpWidget(const SizedBox());
    await ouvrir(tester, client);
    expect((etat().catalogue.isEmpty, etat().icones['carotte']), (true, 'carrot'));
    await tester.tap(ligneDe('carotte'));
    await tester.pumpAndSettle();
    coupe = false;
    await tester.tap(find.bySemanticsIdentifier('courses-reessayer').hitTestable());
    await tester.pumpAndSettle();
    expect(etat().catalogue, isNotEmpty);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('quick ticks on a slow network each leave once, and one cut on the way is kept', (tester) async {
    final envoyees = <String>[];
    var coupe = true;
    await ouvrir(
      tester,
      compter(envoyees, (nom) async {
        await Future<void>.delayed(const Duration(seconds: 1));
        if (coupe && nom == 'tomate') throw http.ClientException('hors ligne');
        return null;
      }),
    );
    for (final nom in ['épinards frais', 'carotte', 'tomate']) {
      await tester.tap(ligneDe(nom));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(envoyees, ['épinards frais', 'carotte']);
    expect(nombre('7'), findsWidgets);

    coupe = false;
    await tester.tap(find.bySemanticsIdentifier('courses-reessayer').hitTestable());
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(envoyees, ['épinards frais', 'carotte', 'tomate']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tick the server refuses is said and does not hold back the next ones', (tester) async {
    final envoyees = <String>[];
    await ouvrir(tester, compter(envoyees, (nom) async => nom == 'épinards frais' ? json({'erreurs': ['Refusé.']}, 400) : null));
    await tester.tap(ligneDe('épinards frais'));
    await tester.pumpAndSettle();
    expect(find.text('Refusé.'), findsOneWidget);
    await tester.tap(ligneDe('carotte'));
    await tester.pumpAndSettle();
    expect(envoyees, ['carotte']);
  });

  List<Json> enAttente(WidgetTester tester) => AppScope.of(tester.element(find.byType(LigneArticle).first)).coches;

  testWidgets('a proxy answering 404 while the API is down loses no tick', (tester) async {
    final envoyees = <String>[];
    var arretee = true;
    await ouvrir(tester, compter(envoyees, (nom) async => arretee ? http.Response('404 page not found', 404) : null));
    await tester.tap(ligneDe('carotte'));
    await tester.pumpAndSettle();
    expect(envoyees, isEmpty);
    expect(enAttente(tester), hasLength(1));
    arretee = false;
    await tester.tap(find.bySemanticsIdentifier('courses-reessayer').hitTestable());
    await tester.pumpAndSettle();
    expect(envoyees, ['carotte']);
    expect(enAttente(tester), isEmpty);
  });

  testWidgets('the same article ticked offline in two weeks keeps both ticks', (tester) async {
    SharedPreferences.setMockInitialValues({
      'courses-attente': jsonEncode([
        {'semaine': '2026-W41', 'nom': 'carotte', 'body': {'coche': true}},
      ]),
    });
    await ouvrir(tester, compter([], (nom) async => throw http.ClientException('hors ligne')));
    await tester.tap(ligneDe('carotte'));
    await tester.pumpAndSettle();
    expect([for (final o in enAttente(tester)) o['semaine']], ['2026-W41', '2026-W40']);
  });

  testWidgets('a tick sent once the network is back also reads the catalogue missed at launch', (tester) async {
    var coupe = false;
    final serveur = serveurCourses(coursesPleines(pris: const []));
    final client = MockClient((r) async => coupe ? throw http.ClientException('hors ligne') : relayer(serveur, r));
    await ouvrir(tester, client);
    coupe = true;
    await tester.pumpWidget(const SizedBox());
    await ouvrir(tester, client);
    coupe = false;
    await tester.tap(ligneDe('carotte'));
    await tester.pumpAndSettle();
    expect(AppScope.of(tester.element(find.byType(LigneArticle).first)).catalogue, isNotEmpty);
  });

  test('loading a household for its reminders keeps its ingredient drawings', () async {
    final serveur = serveurCourses(coursesPleines());
    AppState etat(http.Client client) => AppState(Api(client: client, jeton: 'tok'), espace: 'e1', onLogout: () {}, today: DateTime(2026, 9, 26));
    await etat(serveur).refresh();
    await etat(serveur).chargerPourRappels();
    await Future<void>.delayed(Duration.zero);
    final coupe = etat(MockClient((r) async => throw http.ClientException('hors ligne')));
    await coupe.refresh();
    expect(coupe.icones['carotte'], 'carrot');
  });

  testWidgets('a tick on its way while another household opens is not sent again on return', (tester) async {
    final envoyees = <String>[];
    await ouvrir(
      tester,
      compter(envoyees, (nom) async {
        await Future<void>.delayed(const Duration(seconds: 1));
        return null;
      }),
    );
    await tester.tap(ligneDe('carotte'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    final prefs = await SharedPreferences.getInstance();
    expect(envoyees, ['carotte']);
    expect(prefs.getString(prefs.getKeys().singleWhere((c) => c.endsWith('courses-attente'))), '[]');
  });

  testWidgets('a tick made while the catalogue is being read again leaves too', (tester) async {
    var coupe = false;
    final envoyees = <String>[];
    final serveur = compter(envoyees, (nom) async => null);
    final client = MockClient((r) async {
      if (coupe) throw http.ClientException('hors ligne');
      if (envoyees.isNotEmpty && r.url.path == '/catalogue') await Future<void>.delayed(const Duration(seconds: 5));
      return relayer(serveur, r);
    });
    await ouvrir(tester, client);
    coupe = true;
    await tester.pumpWidget(const SizedBox());
    await ouvrir(tester, client);
    coupe = false;
    for (final nom in ['carotte', 'tomate']) {
      await tester.tap(ligneDe(nom));
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(envoyees, ['carotte', 'tomate']);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  test('reminders cut halfway leave the neighbouring weeks in the offline copy', () async {
    final serveur = serveurCourses(coursesPleines());
    AppState etat(Future<http.Response> Function(http.Request) repondre) =>
        AppState(Api(client: MockClient(repondre), jeton: 'tok'), espace: 'e1', onLogout: () {}, today: DateTime(2026, 9, 26));
    await etat((r) => relayer(serveur, r)).refresh();
    await etat((r) async {
      if (r.url.path.endsWith('W39') || r.url.path.endsWith('W41')) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        throw http.ClientException('hors ligne');
      }
      return relayer(serveur, r);
    }).chargerPourRappels();
    final coupe = etat((r) async => throw http.ClientException('hors ligne'));
    await coupe.refresh();
    expect((coupe.semainePassee?['semaine'], coupe.suivante?['semaine']), ('2026-W39', '2026-W41'));
  });

  test('what is done during a refresh that then fails stays on screen', () async {
    final serveur = serveurCourses(coursesPleines(pris: const []));
    var echoue = false;
    final s = AppState(
      Api(
        client: MockClient((r) async {
          if (echoue && r.url.path.endsWith('W39')) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            throw http.ClientException('hors ligne');
          }
          return relayer(serveur, r);
        }),
        jeton: 'tok',
      ),
      espace: 'e1',
      onLogout: () {},
      today: DateTime(2026, 9, 26),
    );
    await s.refresh();
    echoue = true;
    final relecture = s.refresh();
    await Future<void>.delayed(const Duration(milliseconds: 25));
    s.setWeek({...s.week!, 'temoin': true});
    await relecture;
    expect((s.horsLigne != null, s.week!['temoin']), (true, true));
  });

  test('on the day the week changes, a network lost halfway keeps the plan being eaten', () async {
    final serveur = serveurCourses(coursesPleines());
    AppState etat(Future<http.Response> Function(http.Request) repondre, DateTime jour) =>
        AppState(Api(client: MockClient(repondre), jeton: 'tok'), espace: 'e1', onLogout: () {}, today: jour);
    final samedi = etat((r) => relayer(serveur, r), DateTime(2026, 9, 26));
    await samedi.refresh();
    final vendredi = etat((r) async {
      if (r.url.path.startsWith('/semaines/') && !r.url.path.endsWith('W41')) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        throw http.ClientException('hors ligne');
      }
      return relayer(serveur, r);
    }, DateTime(2026, 10, 2));
    // l'app restée ouverte garde encore l'avant-dernière semaine en mémoire
    vendredi.semainePassee = samedi.semainePassee;
    await vendredi.refresh();
    expect((samedi.semaine, vendredi.semaine), ('2026-W40', '2026-W41'));
    expect(vendredi.semainePassee?['semaine'], '2026-W40');
  });

  test('without a network, a next week validated early stays the active one', () async {
    final serveur = serveurCourses(coursesPleines());
    final w41 = {...coursesPleines(), 'semaine': '2026-W41', 'debut': '2026-10-05'};
    var coupe = false;
    AppState etat() => AppState(
      Api(
        client: MockClient((r) async {
          if (coupe && !r.url.path.endsWith('W40') && r.url.path.startsWith('/semaines/')) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            throw http.ClientException('hors ligne');
          }
          return switch (r.url.path) {
            '/semaines/2026-W40' => json(semaineVide('2026-W40')),
            '/semaines/2026-W41' => json(w41),
            _ => relayer(serveur, r),
          };
        }),
        jeton: 'tok',
      ),
      espace: 'e1',
      onLogout: () {},
      today: DateTime(2026, 9, 26),
    );
    final avant = etat();
    await avant.refresh();
    expect(avant.semaine, '2026-W41');
    coupe = true;
    final apres = etat();
    await apres.refresh();
    expect((apres.semaine, apres.week?['semaine']), ('2026-W41', '2026-W41'));
  });

  Future<AppState> relanceSansReseau(Json semaine, DateTime le, {Json? sejour}) async {
    final serveur = serveurCourses(coursesPleines());
    var coupe = false;
    final moi = moiFixture();
    AppState etat(DateTime jour) => AppState(
      Api(
        client: MockClient((r) async {
          if (coupe) throw http.ClientException('hors ligne');
          if (r.url.path == '/moi') return json({...moi, 'foyer': {...moi['foyer'] as Json, 'sejour': sejour}});
          return r.url.path == '/semaines/${semaine['semaine']}' ? json(semaine) : relayer(serveur, r);
        }),
        jeton: 'tok',
      ),
      espace: 'e1',
      onLogout: () {},
      today: jour,
    );
    await etat(DateTime(2026, 9, 26)).refresh();
    coupe = true;
    final apres = etat(le);
    await apres.refresh();
    return apres;
  }

  test('on Friday without a network, the next week validated beforehand has its shopping list', () async {
    final s = await relanceSansReseau({...coursesPleines(), 'semaine': '2026-W41', 'debut': '2026-10-05'}, DateTime(2026, 10, 2));
    expect((s.semaine, s.week?['semaine'], s.semainePassee?['semaine']), ('2026-W41', '2026-W41', '2026-W40'));
  });

  test("a trip's last week stays the active one on a start without a network", () async {
    final s = await relanceSansReseau(coursesPleines(), DateTime(2026, 10, 2), sejour: {'debut': {'jour': '2026-09-28', 'moment': 'midi'}, 'fin': {'jour': '2026-10-04', 'moment': 'soir'}, 'annule': false});
    expect((s.semaine, s.week?['semaine']), ('2026-W40', '2026-W40'));
  });
}
