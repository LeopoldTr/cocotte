// Les séjours : quel foyer s'ouvre, ce que la maison sait des absents, prévoir et changer un séjour, et les rappels de chacun.
import 'dart:convert';

import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/home.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/main.dart';
import 'package:batch_cooking/semaine/absences.dart';
import 'package:batch_cooking/semaine/bandes.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/espaces.dart';
import 'fixtures/foyer.dart';
import 'fixtures/sejours.dart';
import 'fixtures/serveur.dart';

Sejour sejour((int, String) debut, (int, String) fin, {bool annule = false}) =>
    Sejour((jour: DateTime(2026, 10, debut.$1), moment: debut.$2), (jour: DateTime(2026, 10, fin.$1), moment: fin.$2), annule: annule);
Espace lieu(String id, [Sejour? s]) => Espace(id: id, jeton: id, foyer: id, nom: id, sejour: s);
String? applique(List<Espace> es, DateTime quand, [String? actif]) => foyerApplique(es, prochainCreneau(quand), actif);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the household of the next meal: noon passes at 2 pm, the evening at 9 pm, by the phone clock', () {
    final es = [lieu('maison'), lieu('chalet', sejour((7, 'soir'), (9, 'midi')))];
    expect(
      [for (final d in [DateTime(2026, 10, 7, 13, 59), DateTime(2026, 10, 7, 14), DateTime(2026, 10, 9, 13), DateTime(2026, 10, 9, 14)]) applique(es, d)],
      ['maison', 'chalet', 'chalet', 'maison'],
    );
    // la veille au soir, une fois dîné, le midi du lendemain compte déjà
    expect(applique([lieu('maison'), lieu('chalet', sejour((7, 'midi'), (9, 'midi')))], DateTime(2026, 10, 6, 21)), 'chalet');
  });

  test('overlapping trips: the later one wins, a cancelled one never does, and homes keep the one on screen', () {
    final long = lieu('long', sejour((1, 'midi'), (20, 'soir'))), court = lieu('court', sejour((7, 'midi'), (8, 'soir')));
    expect(applique([lieu('maison'), long, court], DateTime(2026, 10, 7, 10)), 'court');
    expect(applique([lieu('maison'), long, court], DateTime(2026, 10, 9, 10)), 'long');
    expect(applique([lieu('maison'), lieu('x', sejour((1, 'midi'), (20, 'soir'), annule: true))], DateTime(2026, 10, 7, 10)), 'maison');
    expect(applique([lieu('a'), lieu('b')], DateTime(2026, 10, 7), 'b'), 'b');
    // un invité qui n'a que le séjour y reste
    expect(applique([lieu('x', sejour((1, 'midi'), (2, 'soir')))], DateTime(2026, 10, 7), 'x'), 'x');
  });

  test('a trip prepares its first week long before, and its last one after', () {
    final s = Sejour((jour: DateTime(2026, 12, 27), moment: 'soir'), (jour: DateTime(2027, 1, 5), moment: 'midi'));
    expect([for (final d in [DateTime(2026, 10), DateTime(2026, 12, 28), DateTime(2027, 1, 4), DateTime(2027, 3)]) semaineAPreparer(d, 7, s)], ['2026-W53', '2026-W53', '2027-W01', '2027-W01']);
  });

  Future<void> ouvrir(WidgetTester tester, DateTime quand, {FakeRappels? rappels, List<String>? calls, List<Map<String, Object?>>? corps, Map<String, Object?>? semaine, Map<String, Object?>? duChalet}) async {
    tester.view.physicalSize = const Size(1200, 7000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues(maisonEtChalet());
    await tester.pumpWidget(BatchApp(client: serveurSejours(calls: calls, corps: corps, semaine: semaine, duChalet: duChalet), today: quand, rappels: rappels));
    await tester.pumpAndSettle();
  }

  AppState etat(WidgetTester tester) => AppScope.of(tester.element(find.byType(Home)));

  testWidgets('the app opens on the trip while it lasts, says which, and the home is still one touch away', (tester) async {
    await ouvrir(tester, DateTime(2026, 9, 30, 18));
    expect(find.text('Le chalet, semaine du 28 sept.'), findsOneWidget);
    await tester.tap(find.bySemanticsIdentifier('changer-foyer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Maison'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Maison, semaine du'), findsOneWidget);
    // revenir dans l'app ne défait pas ce choix : le foyer du moment n'a pas changé
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.textContaining('Maison, semaine du'), findsOneWidget);
  });

  testWidgets('before and after the trip the app opens on the home; once over, the trip leaves the switcher but stays readable in Foyer', (tester) async {
    await ouvrir(tester, DateTime(2026, 9, 28, 10));
    expect(etat(tester).espace, 'e1');
    await tester.pumpWidget(const SizedBox());
    await ouvrir(tester, DateTime(2026, 10, 2, 15));
    expect(etat(tester).espace, 'e1');
    await tester.tap(find.bySemanticsIdentifier('changer-foyer'));
    await tester.pumpAndSettle();
    expect(find.text('Le chalet'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Séjours finis ou annulés'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Le chalet'));
    await tester.pumpAndSettle();
    expect(etat(tester).espace, 'e2');
  });

  testWidgets('planning a trip sends where, when and who; those who stay and the guest with allergies are clear', (tester) async {
    final corps = <Map<String, Object?>>[];
    await ouvrir(tester, DateTime(2026, 9, 28, 10), corps: corps);
    await tester.tap(find.text('Foyer'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('prevoir-sejour'));
    await tester.pumpAndSettle();
    // sans lieu, la page le demande
    await tester.tap(find.bySemanticsIdentifier('enregistrer-sejour'));
    await tester.pumpAndSettle();
    expect(find.text('Donne un nom au séjour.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'La mer');
    await tester.tap(find.bySemanticsIdentifier('sejour-debut-midi'));
    await tester.tap(find.bySemanticsIdentifier('vient-marie'));
    await tester.pumpAndSettle();
    expect(find.text('Emma a une allergie : arachides.'), findsOneWidget);
    await tester.tap(find.bySemanticsIdentifier('ajouter-invite'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Noé');
    await tester.tap(find.bySemanticsIdentifier('invite-allergie-lait'));
    await tester.tap(find.bySemanticsIdentifier('invite-ajouter'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse, reason: 'le clavier cacherait les allergies');
    expect(find.text('Noé a une allergie : lait.'), findsOneWidget);
    await tester.tap(find.bySemanticsIdentifier('enregistrer-sejour'));
    await tester.pumpAndSettle();
    final envoi = corps.firstWhere((c) => c.containsKey('POST /moi/sejours'))['POST /moi/sejours']! as Map;
    expect([envoi['nom'], envoi['debut'], envoi['fin'], envoi['membres']], [
      'La mer',
      {'jour': '2026-10-02', 'moment': 'midi'},
      {'jour': '2026-10-04', 'moment': 'soir'},
      ['m3'],
    ]);
    expect((envoi['invites'] as List).single['profil']['allergenes'], ['lait']);
    // la maison reste à l'écran, le séjour l'a rejointe
    expect([etat(tester).espace, etat(tester).sejoursOuverts.map((e) => e.nom)], ['e1', ['Le chalet', 'La mer']]);
  });

  testWidgets('cancelling a trip says what changes in the confirmed weeks', (tester) async {
    await ouvrir(tester, DateTime(2026, 9, 30, 18));
    await tester.tap(find.text('Foyer'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('changer-dates'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('annuler-sejour'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('confirmer'));
    await tester.pumpAndSettle();
    expect(find.text('Séjour annulé'), findsWidgets);
    expect(find.textContaining('Une semaine est déjà validée.'), findsOneWidget);
    expect(find.text('Alex sera là : 4 repas à prévoir, de mercredi soir à vendredi midi'), findsOneWidget);
    // une fois lu, l'app revient à la maison
    await tester.tap(find.bySemanticsIdentifier('sejour-compris'));
    await tester.pumpAndSettle();
    expect(etat(tester).espace, 'e1');
  });

  testWidgets('a home nobody lives in this week proposes nothing', (tester) async {
    final calls = <String>[];
    await ouvrir(tester, DateTime(2026, 9, 26, 10), calls: calls, semaine: semaineSansPersonne());
    expect(find.text('Personne à la maison'), findsOneWidget);
    expect(find.bySemanticsIdentifier('valider'), findsNothing);
    expect(calls.where((c) => c.endsWith('/proposer')), isEmpty);
    await tester.tap(find.bySemanticsIdentifier('voir-sejour'));
    await tester.pumpAndSettle();
    expect(etat(tester).espace, 'e2');
  });

  testWidgets('an absence that began before the week does not invent a departure', (tester) async {
    final semaine = {...semaineDepart(), 'avant_depart': null, 'absents': [{'jour': 1, 'moment': 'midi', 'noms': ['Alex', 'Marie', 'Emma'], 'vide': true}]};
    await ouvrir(tester, DateTime(2026, 9, 26, 10), semaine: semaine);
    expect(find.text('Personne à la maison'), findsOneWidget);
    expect(find.textContaining('tout le monde part'), findsNothing);
  });

  testWidgets('a trip that starts in the evening and ends at noon never says the home is empty', (tester) async {
    await ouvrir(tester, DateTime(2026, 9, 28, 10), duChalet: semaineChalet());
    await tester.tap(find.bySemanticsIdentifier('changer-foyer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Le chalet'));
    await tester.pumpAndSettle();
    expect(etat(tester).espace, 'e2');
    // les jours du séjour, et eux seuls
    expect([for (final b in tester.widgetList<BandeJour>(find.byType(BandeJour))) b.r.jour], [3, 4, 5]);
    expect(find.byType(BandeDepart), findsNothing);
  });

  test('only the meals of the trip can be missed: before the arrival and after the departure is no absence', () {
    final semaine = semaineChalet();
    final absents = semaine['absents']! as List;
    expect(Absences(semaine).depart, isNull);
    // dans une maison, les mêmes repas sans personne restent une absence, avec son retour
    final maison = Absences({...semaine, 'sejour': null});
    expect([maison.depart?.$1, maison.depart?.$2.moment, maison.retour?.jour.day, maison.retour?.moment], [1, 'midi', 30, 'soir']);
    // tous partis ailleurs pendant le séjour : une vraie absence
    final ailleurs = Absences({...semaine, 'absents': [...absents.take(5), {'jour': 4, 'moment': 'midi', 'noms': ['Alex'], 'vide': true}, ...absents.skip(5)]});
    expect([ailleurs.depart?.$1, ailleurs.parti(1, 'midi'), ailleurs.retour?.jour.day, ailleurs.retour?.moment], [4, false, 1, 'soir']);
  });

  testWidgets('reminders cover the trip from home, each with its name, and the home goes quiet while away', (tester) async {
    final rappels = FakeRappels();
    await ouvrir(tester, DateTime(2026, 9, 24, 10), rappels: rappels);
    final titres = [for (final (quand, titre, _) in rappels.programmes.last) (quand, titre)];
    expect(titres.map((r) => r.$2), containsAll(['Maison : Demain, batch : les courses sont faites\u00a0?', 'Le chalet : Choisis le menu de la semaine prochaine']));
    await tester.pumpWidget(const SizedBox());

    // au chalet, la maison se tait jusqu'au retour
    final surPlace = FakeRappels();
    await ouvrir(tester, DateTime(2026, 9, 30, 18), rappels: surPlace);
    final maison = surPlace.programmes.last.where((r) => r.$2.startsWith('Maison'));
    expect(maison.every((r) => r.$1.isAfter(DateTime(2026, 10, 2, 14))), isTrue);
  });

  testWidgets('a guest whose own home is on the phone links both profiles when joining', (tester) async {
    final corps = <Map<String, Object?>>[];
    FlutterSecureStorage.setMockInitialValues({
      'espaces': jsonEncode({'actif': 'e1', 'liste': [{'id': 'e1', 'jeton': 'tok', 'nom': 'Maison', 'foyer': 'f1', 'code': 'ABCDEFGH'}]}),
    });
    final chalet = chaletMoi();
    await tester.pumpWidget(
      BatchApp(
        today: DateTime(2026, 9, 28, 10),
        client: MockClient((r) async {
          if (r.url.path == '/foyers/personnes') return json({'foyer': {'nom': 'Le chalet'}, 'membres': <Object>[]});
          if (r.url.path == '/foyers/rejoindre') return json({'foyer': chalet['foyer'], 'membre': {'id': 'm9', 'nom': 'Zoé'}, 'jeton': 'chalet'}, 201);
          return relayer(serveurSejours(corps: corps), r);
        }),
      ),
    );
    await tester.pumpAndSettle();
    final navigateur = tester.element(find.byType(Home));
    AppScope.of(navigateur).selecteur!.ajouter(creer: false, code: 'CHALET26');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('continuer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pas dans la liste'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Zoé');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('rejoindre-foyer'));
    await tester.pumpAndSettle();
    expect(corps.where((c) => c.containsKey('POST /moi/espaces/relier')).map((c) => c.values.single), [{'jeton': 'tok'}]);
  });

  testWidgets('dates turn a linked household into a trip, each record matched with the home', (tester) async {
    final corps = <Map<String, Object?>>[];
    tester.view.physicalSize = const Size(1200, 7000);
    addTearDown(tester.view.reset);
    // deux foyers reliés d'avant les séjours : aucun n'a de dates
    final liste = jsonDecode(maisonEtChalet(actif: 'e2')['espaces']!) as Map<String, dynamic>;
    (liste['liste'] as List).last.remove('sejour');
    FlutterSecureStorage.setMockInitialValues({'espaces': jsonEncode(liste)});
    await tester.pumpWidget(BatchApp(client: serveurSejours(corps: corps, dates: false), today: DateTime(2026, 9, 28, 10)));
    await tester.pumpAndSettle();
    expect(etat(tester).espace, 'e2');
    await tester.tap(find.text('Foyer'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('dater-foyer'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('est-emma-autre'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('enregistrer-sejour'));
    await tester.pumpAndSettle();
    final envoi = corps.firstWhere((c) => c.containsKey('PUT /foyer/sejour'))['PUT /foyer/sejour']! as Map;
    expect(envoi['debut'], {'jour': '2026-10-02', 'moment': 'soir'});
    expect([for (final p in envoi['personnes'] as List) p['source']], ['m1', 'm2']);
    // le séjour ne s'applique pas encore : l'app est revenue à la maison
    expect(etat(tester).espace, 'e1');
  });

  test('the phone keeps the dates of a trip for the next launch without network', () async {
    FlutterSecureStorage.setMockInitialValues(maisonEtChalet());
    final e = await Espaces.lire();
    final api = Api(client: MockClient((_) async => http.Response(jsonEncode({'espaces': [{'id': 'f2', 'nom': 'Le chalet', 'sejour': {'debut': {'jour': '2026-10-05', 'moment': 'midi'}, 'fin': {'jour': '2026-10-06', 'moment': 'soir'}, 'etat': 'a_venir'}, 'personnes': ['Alex']}]}), 200)), jeton: 'tok');
    expect(await e.synchroniser(api), isTrue);
    expect(await e.synchroniser(api), isFalse);
    final relu = (await Espaces.lire()).liste.last;
    expect([relu.sejour!.debut.jour, relu.personnes], [DateTime(2026, 10, 5), ['Alex']]);
    expect(((await foyersEnregistres())['liste'] as List).first.containsKey('sejour'), isFalse);
  });
}
