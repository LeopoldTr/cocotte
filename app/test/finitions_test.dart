
import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/home.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/core/weeks.dart';
import 'package:batch_cooking/cuisine/etape.dart';
import 'package:batch_cooking/main.dart';
import 'package:batch_cooking/recettes/doses.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/etapes.dart';
import 'fixtures/foyer.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  group('lot 7 — accessibilité, rappels, nutrition, finitions', lot7Tests);
}

void lot7Tests() {
  final today = DateTime(2026, 9, 26);

  Future<void> choisirDinde(WidgetTester tester) async {
    await toutesNosRecettes(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dinde tomate'));
    await tester.pumpAndSettle();
  }

  testWidgets('a portion change is announced with the dish, its value and the totals', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    await tester.pumpWidget(BatchApp(client: fakeServer([]), today: today));
    await tester.pumpAndSettle();
    await choisirDinde(tester);
    tester.takeAnnouncements();
    await tester.tap(find.byTooltip('Ajouter des portions : Dinde tomate'));
    await tester.pumpAndSettle();
    expect(tester.takeAnnouncements().map((a) => a.message), ['Dinde tomate : 6 portions. Sélection : 6/20 portions, 112 €']);
  });

  testWidgets('a cooking step reads as one node per gesture, after its header', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final handle = tester.ensureSemantics();
    final etapes = orchestree();
    etapes[0] = etape([
      ['Couper ', dose(300, 'g'), ' de poivron rouge sur la planche.'],
      ['Réserver dans un saladier.'],
    ], min: 8, pour: ['dinde']);
    await tester.pumpWidget(BatchApp(client: fakeServer([], withWeek: true, orchestree: etapes), today: today));
    await tester.pumpAndSettle();
    await ouvrirSession(tester);
    // l'étape affichée seule : la liste des étapes montre le texte entier, pas découpé en gestes
    Finder dansLaCarte(Finder f) => find.descendant(of: find.byType(EtapeCuisine), matching: f);
    final geste1 = tester.getSemantics(dansLaCarte(find.textContaining('Couper 450 g')));
    final geste2 = tester.getSemantics(dansLaCarte(find.textContaining('Réserver dans')));
    expect(geste1.label, 'Couper 450 g de poivron rouge sur la planche.');
    expect(geste2.label, 'Réserver dans un saladier.');
    // un nœud chacun, dans l'ordre de l'écran : en-tête, puis les gestes
    final noeuds = [
      for (final f in [find.textContaining('Étape 1 sur 2'), dansLaCarte(find.textContaining('Couper 450 g'))]) (tester.getSemantics(f).id, tester.getTopLeft(f).dy),
    ];
    expect({for (final n in noeuds) n.$1}, hasLength(2));
    expect([for (final n in noeuds) n.$2], orderedEquals([...noeuds.map((n) => n.$2)]..sort()));
    expect(geste1.id, isNot(geste2.id));
    handle.dispose();
  });

  testWidgets('the recipe page titles its app bar, reads kcal as text, hides ingredient icons, and shows child portions, references and salt alerts', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final handle = tester.ensureSemantics();
    // Yanis a une part de 0,5 : un enfant
    final serveur = fakeServer([], moi: moiFixture(membres: [alex(), famille()[2]]));
    await tester.pumpWidget(
      BatchApp(
        client: MockClient(
          (r) async => switch (r.url.path) {
            '/recettes' => json([
              {
                ...recette,
                'nutrition': {...recette['nutrition'] as Map, 'sel': 3.2},
                'alertes_nutrition': [
                  {'code': 'nutrition', 'bloquante': false, 'texte': 'sel : 3,2 g par portion, au-dessus de 2,5 g'},
                ],
              },
            ]),
            '/catalogue' => json([
              {'nom': 'filet de dinde', 'alias': <String>[], 'icone': 'dinde'},
            ]),
            _ => await relayer(serveur, r),
          },
        ),
        today: today,
      ),
    );
    await tester.pumpAndSettle();
    await choisirDinde(tester);
    await tester.tap(find.byTooltip('Voir la recette, pas pour nous…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voir la recette'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(AppBar), matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Dinde tomate')), findsOneWidget);
    expect(find.byType(Image), findsWidgets);
    expect(find.byWidgetPredicate((w) => w is Image && !w.excludeFromSemantics), findsNothing);
    // l'en-tête ne montre qu'une puce vers le détail, pour rester léger sur petit écran
    expect(find.text('1 alerte nutrition'), findsOneWidget);
    expect(find.text('sel : 3,2 g par portion, au-dessus de 2,5 g'), findsNothing);
    // l'énergie, ses repères et le détail des alertes sous l'onglet Nutrition
    await tester.ensureVisible(find.text('Nutrition'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nutrition'));
    await tester.pumpAndSettle();
    expect(find.text('sel : 3,2 g par portion, au-dessus de 2,5 g'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('456 kilocalories par portion')), findsOneWidget);
    // Yanis a une part de 0,5 : la portion enfant (moitié) s'affiche
    expect(find.textContaining('Portion enfant (moitié) : 228 kcal · 1,6 g de sel'), findsOneWidget);
    expect(find.textContaining('enfant de 4 à 10 ans : environ 3 g de sel'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a failed action shows the offline banner in the page body, with the time of the data', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final serveur = fakeServer([]);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async => r.method == 'PUT' ? throw http.ClientException('hors ligne') : relayer(serveur, r)),
        today: today,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Pas de connexion · données de'), findsNothing);
    await choisirDinde(tester);
    expect(find.textContaining('Pas de connexion · données de'), findsOneWidget);
    expect(find.descendant(of: find.byType(AppBar), matching: find.textContaining('Pas de connexion')), findsNothing);
  });

  test('reminders: an honest friday message, then the eve of the cooking day once the week is chosen', () {
    // vendredi matin : la semaine cible est déjà la 40, cuisinée le dimanche 27
    final s = AppState(Api(), espace: 'e1', onLogout: () {}, today: DateTime(2026, 9, 25, 10))
      ..me = moiFixture()
      ..week = {'semaine': '2026-W40', 'menu': null};
    expect(s.rappelsAVenir, [(DateTime(2026, 9, 25, 18), 'Choisis le menu de la semaine prochaine', 'Pars du catalogue ou demande des idées à ton assistant.')]);
    s.week = {
      'semaine': '2026-W40',
      'menu': {'plats': []},
      'rapport': {'planning': []},
    };
    expect(s.rappelsAVenir, [(DateTime(2026, 9, 26, 19), 'Demain, batch : les courses sont faites ?', 'La session de cuisine est prévue dimanche.')]);
  });

  testWidgets('the household page lists the upcoming reminders, turns them off, and asks again for a refused permission', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final rappels = FakeRappels(autorise: false);
    await tester.pumpWidget(BatchApp(client: fakeServer([], withWeek: true), today: today, rappels: rappels));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rappels'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Autoriser les notifications'));
    await tester.pumpAndSettle();
    expect(rappels.demandes, 1);
    expect(find.text('Autoriser les notifications'), findsNothing);
    expect(find.text('Demain, batch : les courses sont faites ?'), findsOneWidget);
    expect(rappels.programmes.last, isNotEmpty);
    await tester.tap(find.text('Rappels sur ce téléphone'));
    await tester.pumpAndSettle();
    expect(rappels.programmes.last, isEmpty);
    expect(find.text('Demain, batch : les courses sont faites ?'), findsNothing);
    expect((await SharedPreferences.getInstance()).getBool('rappels-coupes'), isTrue);
  });

  test('an update dismissed with « Plus tard » is not offered again for the same build', () async {
    SharedPreferences.setMockInitialValues({});
    var publie = 12;
    final api = Api(client: MockClient((_) async => json({'build': publie})));
    expect(await majAProposer(api, 10), 12);
    await plusTard(12);
    expect(await majAProposer(api, 10), isNull);
    publie = 13;
    expect(await majAProposer(api, 10), 13);
    expect(await majAProposer(api, 0), isNull);
  });

  test('texts agree in number and spoons count in quarters', () {
    expect(quantite({'qte': 0.8, 'unite': 'cc'}), '¾ c. à café');
    expect(quantite({'qte': 1.5, 'unite': 'cs'}), '1½ c. à soupe');
    expect(quantite({'qte': 16, 'unite': 'piece', 'nom': 'œuf'}), '16');
    expect(segmentTexte(dose(1, 'cc'), 0.8), '¾ c. à café');
    expect(duree(175), '2 h 55');
    expect(duree(40), '40 min');
  });
}
