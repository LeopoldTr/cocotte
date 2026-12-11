import 'dart:async';

import 'package:batch_cooking/core/home.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/espaces.dart';
import 'fixtures/foyer.dart';
import 'fixtures/serveur.dart';

void main() {
  final today = DateTime(2026, 9, 26);
  late List<String> callsA;
  late List<String> callsB;
  late MockClient a;
  late MockClient b;

  setUp(() {
    callsA = [];
    callsB = [];
    a = fakeServer(callsA, withWeek: true);
    b = fakeServer(callsB, moi: lesArcs(moiFixture()));
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> ouvrirSelecteur(WidgetTester tester, String actuel) async {
    await tester.tap(find.byTooltip('Changer de foyer (actuel : $actuel)'));
    await tester.pumpAndSettle();
    expect(find.text('Tes foyers sur ce téléphone'), findsOneWidget);
  }

  Future<void> voirFoyer(WidgetTester tester) async {
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
  }

  testWidgets('switching household reloads everything from the other one, without mixing their data', (tester) async {
    FlutterSecureStorage.setMockInitialValues(deuxFoyers());
    await tester.pumpWidget(BatchApp(client: parJeton({'tok': a, 'arcs': b}, b), today: today));
    await tester.pumpAndSettle();
    expect(callsA, contains('GET /moi'));
    expect(callsB, isEmpty);

    await voirFoyer(tester);
    expect(find.text('Foyer Test'), findsOneWidget);
    await tester.tap(find.text('Semaine').last);
    await tester.pumpAndSettle();
    await ouvrirSelecteur(tester, 'Foyer Test');
    expect(find.text('Affiché'), findsOneWidget);
    await tester.tap(find.text('Les Arcs'));
    await tester.pumpAndSettle();

    expect(callsB, containsAll(['GET /moi', 'GET /recettes', 'GET /semaines/2026-W40']));
    expect((await foyersEnregistres())['actif'], 'e2');
    // l'onglet repart de Semaine, sur le nouveau foyer
    expect(find.byTooltip('Changer de foyer (actuel : Les Arcs)'), findsOneWidget);
    final avant = callsA.length;
    await voirFoyer(tester);
    expect(find.text('Les Arcs'), findsOneWidget);
    expect(find.text('Foyer Test'), findsNothing);
    expect(callsA, hasLength(avant));

    // chaque foyer garde son cache hors ligne sous son préfixe
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('e1/cache'), contains('Foyer Test'));
    expect(prefs.getString('e2/cache'), contains('Les Arcs'));
    expect(prefs.getString('e2/cache'), isNot(contains('Foyer Test')));
  });

  testWidgets('joining another household adds it next to the current one', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final corps = <Map<String, Object?>>[];
    b = fakeServer(callsB, moi: lesArcs(moiFixture()), corps: corps);
    await tester.pumpWidget(BatchApp(client: parJeton({'tok': a, 'tok2': b}, b), today: today));
    await tester.pumpAndSettle();

    await ouvrirSelecteur(tester, 'Foyer Test');
    await tester.tap(find.text('Rejoindre un autre foyer'));
    await tester.pumpAndSettle();
    // le retour depuis le code ramène au foyer affiché
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Changer de foyer (actuel : Foyer Test)'), findsOneWidget);

    await ouvrirSelecteur(tester, 'Foyer Test');
    await tester.tap(find.text('Rejoindre un autre foyer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Code d\'invitation'), 'arcs 2026');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(find.text('Les Arcs'), findsOneWidget);
    await tester.tap(find.text('Emma'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'POST /foyers/rejoindre': {'code': 'arcs 2026', 'membre': 'm3'},
    });
    expect(find.text('Bienvenue Emma !'), findsOneWidget);

    final enregistres = await foyersEnregistres();
    expect([for (final e in enregistres['liste'] as List) (e['nom'], e['jeton'])], [('Foyer Test', 'tok'), ('Les Arcs', 'tok2')]);
    expect(await jetonAffiche(), 'tok2');
  });

  testWidgets('creating another household names it, describes it, and the first one stays one tap away', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final corps = <Map<String, Object?>>[];
    // le foyer est créé avec le jeton du foyer affiché : il appartient à la même personne
    final avecCreation = MockClient((r) async {
      if ('${r.method} ${r.url.path}' != 'POST /moi/espaces') return relayer(a, r);
      corps.add({'${r.method} ${r.url.path}': r.body});
      return json({
        'foyer': {'id': 'f2', 'nom': 'Les Arcs', 'code': 'ARCS2026'},
        'membre': {'id': 'm1', 'nom': 'Léo'},
        'jeton': 'arcs',
      }, 201);
    });
    b = fakeServer(callsB, moi: lesArcs(nouveauFoyer()));
    await tester.pumpWidget(BatchApp(client: parJeton({'tok': avecCreation, 'arcs': b}, b), today: today));
    await tester.pumpAndSettle();

    await ouvrirSelecteur(tester, 'Foyer Test');
    await tester.tap(find.text('Créer un autre foyer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nom du foyer (facultatif)'), 'Les Arcs');
    await tester.enterText(find.widgetWithText(TextField, 'Ton prénom'), 'Léo');
    await tester.tap(find.text('Créer le foyer'));
    await tester.pumpAndSettle();
    expect(corps.single, {'POST /moi/espaces': '{"membre":"Léo","nom":"Les Arcs"}'});
    expect(find.text('Étape 1/8'), findsOneWidget);

    // le questionnaire du nouveau foyer n'enferme pas : on revient au premier, puis au nouveau, à la même étape
    await ouvrirSelecteur(tester, 'Les Arcs');
    await tester.tap(find.text('Foyer Test'));
    await tester.pumpAndSettle();
    expect(find.text('Étape 1/8'), findsNothing);
    expect(find.byTooltip('Changer de foyer (actuel : Foyer Test)'), findsOneWidget);
    await ouvrirSelecteur(tester, 'Foyer Test');
    await tester.tap(find.text('Les Arcs'));
    await tester.pumpAndSettle();
    expect(find.text('Étape 1/8'), findsOneWidget);
  });

  testWidgets('a household created for the person shows up at start and in the selector, without a code or leaving the shown one', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final autres = <Map<String, dynamic>>[];
    final emis = <String>[];
    await tester.pumpWidget(BatchApp(client: parJeton({'tok': avecAutres(a, autres, emis: emis), 'jeton-f2': b}, b), today: today));
    await tester.pumpAndSettle();
    expect((await foyersEnregistres())['liste'], hasLength(1));

    // créé côté serveur pendant que l'app tourne : il apparaît à l'ouverture du sélecteur
    autres.add({'id': 'f2', 'nom': 'Les Arcs', 'code': 'ARCS2026'});
    await ouvrirSelecteur(tester, 'Foyer Test');
    expect(find.text('Les Arcs'), findsOneWidget);
    expect(find.text('Affiché'), findsOneWidget);
    expect(await jetonAffiche(), 'tok');
    Navigator.pop(tester.element(find.text('Les Arcs')));
    await tester.pumpAndSettle();
    await ouvrirSelecteur(tester, 'Foyer Test');
    expect(find.text('Les Arcs'), findsOneWidget);
    expect(emis, ['f2']);

    await tester.tap(find.text('Les Arcs'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Changer de foyer (actuel : Les Arcs)'), findsOneWidget);
    expect(callsB, contains('GET /moi'));

    // oublié ici, il ne revient plus à chaque ouverture
    await ouvrirSelecteur(tester, 'Les Arcs');
    await tester.tap(find.byTooltip('Oublier Les Arcs sur ce téléphone'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Oublier'));
    await tester.pumpAndSettle();
    await ouvrirSelecteur(tester, 'Foyer Test');
    expect(find.text('Les Arcs'), findsNothing);
    expect(emis, ['f2']);
  });

  testWidgets('forgetting a household asks first, then keeps only the other one on the phone', (tester) async {
    FlutterSecureStorage.setMockInitialValues(deuxFoyers());
    SharedPreferences.setMockInitialValues({'e2/evenement-vu': '2026-09-20T00:00:00.000Z'});
    await tester.pumpWidget(BatchApp(client: parJeton({'tok': a, 'arcs': b}, b), today: today));
    await tester.pumpAndSettle();

    await ouvrirSelecteur(tester, 'Foyer Test');
    await tester.tap(find.byTooltip('Oublier Les Arcs sur ce téléphone'));
    await tester.pumpAndSettle();
    expect(find.text('Oublier « Les Arcs » sur ce téléphone ?'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect((await foyersEnregistres())['liste'], hasLength(2));

    await tester.tap(find.byTooltip('Oublier Les Arcs sur ce téléphone'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Oublier'));
    await tester.pumpAndSettle();
    expect([for (final e in (await foyersEnregistres())['liste'] as List) e['nom']], ['Foyer Test']);
    expect((await SharedPreferences.getInstance()).getString('e2/evenement-vu'), isNull);
    // seul le téléphone oublie : le serveur du foyer n'a rien reçu
    expect(callsB, isEmpty);

    // oublier le foyer affiché, le dernier, ramène à l'accueil
    await ouvrirSelecteur(tester, 'Foyer Test');
    await tester.tap(find.byTooltip('Oublier Foyer Test sur ce téléphone'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Oublier'));
    await tester.pumpAndSettle();
    expect(find.text('Créer notre foyer'), findsOneWidget);
    expect(await jetonAffiche(), isNull);
  });

  testWidgets('signing out of the shown household brings the other one, not the welcome screen', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues(deuxFoyers());
    await tester.pumpWidget(BatchApp(client: parJeton({'tok': a, 'arcs': b}, b), today: today));
    await tester.pumpAndSettle();
    await voirFoyer(tester);
    await tester.tap(find.text('Compte et données'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Se déconnecter de ce téléphone'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Se déconnecter'));
    await tester.pumpAndSettle();
    expect(callsA, contains('POST /moi/deconnexion'));
    expect(find.text('Créer notre foyer'), findsNothing);
    expect(find.byTooltip('Changer de foyer (actuel : Les Arcs)'), findsOneWidget);
    expect(await jetonAffiche(), 'arcs');
  });

  testWidgets('a secure storage that cannot be read opens on the welcome screen, not an endless spinner', (tester) async {
    FlutterSecureStorage.setMockInitialValues(StockageAbime());
    await tester.pumpWidget(BatchApp(client: b, today: today));
    await tester.pumpAndSettle();
    expect(find.text('Créer notre foyer'), findsOneWidget);
  });

  testWidgets('a joined household that cannot be saved leaves the shown one usable and selected', (tester) async {
    final stockage = StockageFragile({'jeton': 'tok'});
    FlutterSecureStorage.setMockInitialValues(stockage);
    await tester.pumpWidget(BatchApp(client: parJeton({'tok': a, 'tok2': b}, b), today: today));
    await tester.pumpAndSettle();
    final affiche = AppScope.of(tester.element(find.byType(Home)));
    stockage.ecriture = 'espaces';

    await ouvrirSelecteur(tester, 'Foyer Test');
    await tester.tap(find.text('Rejoindre un autre foyer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Code d\'invitation'), 'ARCS2026');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Emma'));
    await tester.pumpAndSettle();

    expect(affiche.abandonne, isFalse);
    expect(affiche.api.jeton, 'tok');
    expect(affiche.selecteur!.actif, 'e1');
    expect(affiche.selecteur!.espaces.map((e) => e.nom), ['Foyer Test']);
  });

  testWidgets('a refused token of the household left while the joined one loads forgets nothing', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final porte = Completer<void>();
    await tester.pumpWidget(BatchApp(client: parJeton({'tok': a, 'tok2': moiRetenu(b, porte)}, b), today: today));
    await tester.pumpAndSettle();
    final quitte = AppScope.of(tester.element(find.byType(Home)));

    await ouvrirSelecteur(tester, 'Foyer Test');
    await tester.tap(find.text('Rejoindre un autre foyer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Code d\'invitation'), 'ARCS2026');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Emma'));
    await tester.pump();
    // une requête encore en route de l'ancien foyer revient refusée pendant que le nouveau charge
    quitte.onLogout();
    porte.complete();
    await tester.pumpAndSettle();

    expect([for (final e in (await foyersEnregistres())['liste'] as List) e['nom']], ['Foyer Test', 'Les Arcs']);
    expect(await jetonAffiche(), 'tok2');
  });
}
