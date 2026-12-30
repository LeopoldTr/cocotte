// La langue de l'app : le français par défaut, l'autre au choix, gardée sur ce téléphone.
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/core/ui.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/espaces.dart';
import 'fixtures/foyer.dart';
import 'fixtures/plan.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

final _samedi = DateTime(2026, 9, 26);

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => Intl.defaultLocale = null);

  // un téléphone en anglais, assez haut pour voir tout Foyer
  void telephoneAnglais(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 9000);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
  }

  Future<void> ouvrir(WidgetTester tester, http.Client client, {FakeRappels? rappels, List<String>? partages, String? code}) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(BatchApp(client: client, today: _samedi, rappels: rappels, partager: (t) async => partages?.add(t), codeInvitation: code));
    await tester.pumpAndSettle();
  }

  Future<void> toucher(WidgetTester tester, String id) async {
    await tester.tap(find.bySemanticsIdentifier(id).hitTestable());
    await tester.pumpAndSettle();
  }

  AppState etat(WidgetTester tester) => AppScope.of(tester.element(find.bySemanticsIdentifier('langue-fr')));

  testWidgets('an English phone opens in French, and one tap on the welcome screen changes it for good', (tester) async {
    telephoneAnglais(tester);
    await ouvrir(tester, fakeServer([]));
    expect(find.text('Créer notre foyer'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    await toucher(tester, 'changer-langue');
    expect(find.text('Create our household'), findsOneWidget);
    await ouvrir(tester, fakeServer([]));
    expect(find.text('Create our household'), findsOneWidget);
    await tester.tap(find.text('Français'));
    await tester.pumpAndSettle();
    expect(find.text('Créer notre foyer'), findsOneWidget);
  });

  testWidgets('an invitation link opens on its code, where the language can be changed without losing it', (tester) async {
    telephoneAnglais(tester);
    await ouvrir(tester, fakeServer([]), code: 'ABCDEFGH');
    expect(find.text('Ton code d\'invitation'), findsOneWidget);
    await toucher(tester, 'changer-langue');
    expect(find.text('Your invite code'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'ABCDEFGH');
    await tester.tap(find.bySemanticsIdentifier('continuer'));
    await tester.pumpAndSettle();
    await toucher(tester, 'changer-langue');
    expect(find.text('Pas dans la liste'), findsOneWidget);
  });

  testWidgets('choosing English in Foyer changes the screen, the numbers, the reminders, the sharing and what the server answers', (tester) async {
    telephoneAnglais(tester);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final demandes = <(String, String)>[];
    final serveur = fakeServer([], withWeek: true, statut: 'validee');
    final client = MockClient((r) {
      demandes.add((r.url.path, r.headers['accept-language']!));
      return relayer(serveur, r);
    });
    final rappels = FakeRappels();
    final partages = <String>[];
    await ouvrir(tester, client, rappels: rappels, partages: partages);
    expect(demandes.map((d) => d.$2).toSet(), {'fr'});
    await tester.tap(find.byKey(const ValueKey('onglet-foyer')));
    await tester.pumpAndSettle();
    expect(find.text('100\u00a0€'), findsOneWidget);
    await etat(tester).demarrerMinuteur('Riz', 60000);
    await tester.pumpAndSettle();
    expect(rappels.minuteursProgrammes, hasLength(1));
    final avant = rappels.programmes.last;
    demandes.clear();

    await toucher(tester, 'langue-en');
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('€100'), findsOneWidget);
    expect(euros(12.5), '€12.50');
    expect(demandes.map((d) => d.$2).toSet(), {'en'});
    expect(demandes.map((d) => d.$1), contains('/reference'));
    // les mêmes rappels, aux mêmes heures, dans l'autre langue ; le minuteur qui tourne aussi
    final apres = rappels.programmes.last;
    expect(avant, isNotEmpty);
    expect([for (final r in apres) r.$1], [for (final r in avant) r.$1]);
    expect([for (final r in apres) r.$2], isNot([for (final r in avant) r.$2]));
    expect(rappels.minuteursProgrammes, hasLength(2));
    await toucher(tester, 'foyer-inviter');
    await tester.tap(find.text('Send the link'));
    await tester.pumpAndSettle();
    expect(partages.single, isNot(invitation));
    expect(partages.single, contains('household'));
  });

  testWidgets('the choice works without a network and is still there at the next start', (tester) async {
    telephoneAnglais(tester);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    var coupe = false;
    final serveur = fakeServer([]);
    final client = MockClient((r) async => coupe ? throw http.ClientException('hors ligne') : relayer(serveur, r));
    await ouvrir(tester, client);
    coupe = true;
    await tester.tap(find.byKey(const ValueKey('onglet-foyer')));
    await tester.pumpAndSettle();
    await toucher(tester, 'langue-en');
    expect(find.text('Language'), findsOneWidget);
    await ouvrir(tester, client);
    expect(find.text('Household'), findsWidgets);
  });

  testWidgets('the language belongs to the phone: it stays when another household opens', (tester) async {
    telephoneAnglais(tester);
    FlutterSecureStorage.setMockInitialValues(deuxFoyers());
    await ouvrir(tester, fakeServer([]));
    await tester.tap(find.byKey(const ValueKey('onglet-foyer')));
    await tester.pumpAndSettle();
    await toucher(tester, 'langue-en');
    final s = etat(tester);
    final autre = s.selecteur!.espaces.firstWhere((e) => e.id != s.selecteur!.actif);
    await s.selecteur!.basculer(autre.id);
    await tester.pumpAndSettle();
    expect(find.text('Household'), findsWidgets);
    expect((await SharedPreferences.getInstance()).getString('langue'), 'en');
  });

  testWidgets('changing twice while the server is slow ends with the texts of the last choice', (tester) async {
    telephoneAnglais(tester);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final serveur = fakeServer([]);
    // l'anglais, demandé en premier, arrive en dernier
    final client = MockClient((r) async {
      final en = r.headers['accept-language'] == 'en';
      if (en) await Future<void>.delayed(const Duration(seconds: 3));
      if (r.url.path != '/reference') return relayer(serveur, r);
      return json({...referentielFixture, 'rayons_noms': [{'cle': 'Boucherie', 'libelle': en ? 'Meat' : 'Boucherie'}]});
    });
    await ouvrir(tester, client);
    await tester.tap(find.byKey(const ValueKey('onglet-foyer')));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('langue-en'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.bySemanticsIdentifier('langue-fr'));
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(etat(tester).referentiel.rayon('Boucherie'), 'Boucherie');
    expect(find.text('Langue'), findsOneWidget);
  });

  testWidgets('without a network, the words of the server come back in a language already read here', (tester) async {
    telephoneAnglais(tester);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    var coupe = false;
    final serveur = fakeServer([]);
    final client = MockClient((r) async {
      if (coupe) throw http.ClientException('hors ligne');
      if (r.url.path != '/reference') return relayer(serveur, r);
      return json({...referentielFixture, 'rayons_noms': [{'cle': 'Boucherie', 'libelle': r.headers['accept-language'] == 'en' ? 'Meat' : 'Boucherie'}]});
    });
    await ouvrir(tester, client);
    await tester.tap(find.byKey(const ValueKey('onglet-foyer')));
    await tester.pumpAndSettle();
    await toucher(tester, 'langue-en');
    expect(etat(tester).referentiel.rayon('Boucherie'), 'Meat');
    coupe = true;
    await toucher(tester, 'langue-fr');
    expect(etat(tester).referentiel.rayon('Boucherie'), 'Boucherie');
  });

  testWidgets('the refusal of a proposal, an error of the welcome screens: nothing already said stays in the other language', (tester) async {
    telephoneAnglais(tester);
    await ouvrir(tester, MockClient((_) async => throw http.ClientException('hors ligne')), code: 'ABCDEFGH');
    await tester.tap(find.bySemanticsIdentifier('continuer'));
    await tester.pumpAndSettle();
    expect(find.text('Pas de connexion, réessaie plus tard.'), findsOneWidget);
    await toucher(tester, 'changer-langue');
    expect(find.text('Pas de connexion, réessaie plus tard.'), findsNothing);
    await toucher(tester, 'changer-langue');

    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    var serveur = serveurPlan(semaineVide('2026-W40'));
    var demandes = 0;
    await ouvrir(tester, MockClient((r) async {
      if (!r.url.path.endsWith('/proposer')) return relayer(serveur, r);
      demandes++;
      final raison = r.headers['accept-language'] == 'fr' ? 'le budget est trop bas' : 'the budget is too low';
      return json({'erreurs': [raison], 'raison': raison}, 422);
    }));
    expect(find.textContaining('Le budget est trop bas'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('onglet-foyer')));
    await tester.pumpAndSettle();
    await toucher(tester, 'langue-en');
    await tester.tap(find.byKey(const ValueKey('onglet-semaine')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Le budget est trop bas'), findsNothing);
    // rien ne part tout seul : proposer remet à zéro ce qu'un autre téléphone a pu choisir entre-temps
    expect(demandes, 1);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.textContaining('The budget is too low'), findsOneWidget);
    // remplie entre-temps sur un autre téléphone : elle se montre, un refus illisible ne la cache pas
    serveur = serveurPlan(semaineAChoisir(choisis: {'dahl'}));
    await tester.tap(find.byKey(const ValueKey('onglet-foyer')));
    await tester.pumpAndSettle();
    await toucher(tester, 'langue-fr');
    await tester.tap(find.byKey(const ValueKey('onglet-semaine')));
    await tester.pumpAndSettle();
    expect(find.text('Réessayer'), findsNothing);
    expect(find.byKey(const ValueKey('dahl')), findsOneWidget);
  });

  testWidgets('the first question and the welcome of a new member also offer the other language', (tester) async {
    telephoneAnglais(tester);
    await ouvrir(tester, fakeServer([]), code: 'ABCDEFGH');
    await tester.tap(find.bySemanticsIdentifier('continuer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Emma'));
    await tester.pumpAndSettle();
    expect(find.text('Bienvenue Emma\u00a0!'), findsOneWidget);
    await toucher(tester, 'changer-langue');
    expect(find.text('Bienvenue Emma\u00a0!'), findsNothing);
    expect(find.text('Français'), findsOneWidget);
  });
}
