import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'fixtures/catalogue.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

final curry = duCatalogue(
  'c1',
  'Curry de pois chiches',
  avis: [
    {'membre': 'Marie', 'avis': 'aime'},
  ],
  avisFoyer: 'a_convaincre',
);
final gratin = duCatalogue('c2', 'Gratin de courge');
final soupe = duCatalogue('c3', 'Soupe de lentilles');

Future<void> ouvrirDecouvrir(WidgetTester tester, http.Client client) async {
  tester.view.physicalSize = const Size(1080, 2400);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 26)));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Recettes').last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Découvrir des recettes'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Découvrir deals catalogue cards with three answers, by button or by swipe, the ones another member likes first', (tester) async {
    final calls = <String>[];
    final corps = <Map<String, Object?>>[];
    final semaine = semaineChoisie([recette]);
    final client = serveurCatalogue(
      calls,
      corps,
      recettes: [{...recette}, {...curry}, {...gratin}, {...soupe}],
      decouvrir: () => [{...curry}, {...gratin}, {...soupe}],
      semaine: semaine,
      routes: {'PUT /semaines/2026-W40/recettes/c3': (_) => json(semaineChoisie([recette, soupe]))},
    );
    await ouvrirDecouvrir(tester, client);
    expect(calls, contains('GET /decouvrir?n=10'));
    expect(find.text('1 sur 3'), findsOneWidget);
    expect(find.text('Marie aime'), findsOneWidget);
    // trois réponses légendées, chacune un bouton lu par TalkBack
    for (final r in ['Passer', 'J\'aime', 'Cette semaine']) {
      expect(find.byTooltip(r), findsOneWidget);
    }
    await accessible(tester);

    await tester.tap(find.byTooltip('Passer'));
    await tester.pumpAndSettle();
    // glisser vers la droite : j'aime
    await tester.drag(find.text('Gratin de courge'), const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Marie aime'), findsNothing);
    await tester.tap(find.byTooltip('Cette semaine'));
    await tester.pumpAndSettle();
    expect(corps, [
      {'PUT /recettes/c1/avis': {'avis': 'passe'}},
      {'PUT /recettes/c2/avis': {'avis': 'aime'}},
      {'PUT /recettes/c3/avis': {'avis': 'aime'}},
      // le pas du foyer (2 par défaut) : 4 portions, comme un ajout depuis la bibliothèque
      {'PUT /semaines/2026-W40/recettes/c3': {'portions': 4}},
    ]);
    // moins de cartes que demandé : le catalogue est vu
    expect(find.text('Tu as vu toutes les nouvelles recettes.'), findsOneWidget);
    expect(find.text('Encore 10'), findsNothing);

    // les cœurs donnés comptent aussitôt dans la bibliothèque, sans la relire
    final lectures = calls.where((c) => c == 'GET /recettes').length;
    await tester.tap(find.text('Retour aux recettes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filtres'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Seulement les aimées'), 200, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seulement les aimées'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(RegExp(r'^Voir \d')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Gratin de courge', findRichText: true), findsOneWidget);
    expect(find.textContaining('Soupe de lentilles', findRichText: true), findsOneWidget);
    // passé par Alex, mais aimé par Marie : un « J'aime » d'un membre suffit
    expect(find.textContaining('Curry de pois chiches', findRichText: true), findsOneWidget);
    expect(find.textContaining('Dinde tomate', findRichText: true), findsNothing);
    expect(calls.where((c) => c == 'GET /recettes').length, lectures);
  });

  testWidgets('a short drag springs the card back, and the last answer can be undone, the week choice with it', (tester) async {
    final calls = <String>[];
    final client = serveurCatalogue(
      calls,
      [],
      recettes: [{...recette}, {...gratin}, {...soupe}],
      decouvrir: () => [{...gratin}, {...soupe}],
      semaine: semaineChoisie([recette]),
      routes: {'PUT /semaines/2026-W40/recettes/c2': (_) => json(semaineChoisie([recette]))},
    );
    await ouvrirDecouvrir(tester, client);
    // sous le seuil, la carte revient : aucune réponse
    await tester.drag(find.text('Gratin de courge'), const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(find.text('1 sur 2'), findsOneWidget);
    expect(calls.where((c) => c.contains('/avis')), isEmpty);
    IconButton annuler() => tester.widget<IconButton>(find.ancestor(of: find.byIcon(LucideIcons.undo2), matching: find.byType(IconButton)));
    expect(annuler().onPressed, isNull);

    await tester.tap(find.byTooltip('Cette semaine'));
    await tester.pumpAndSettle();
    expect(find.text('2 sur 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('1 sur 2'), findsOneWidget);
    // l'annulation attend l'envoi de la réponse : DELETE après PUT, jamais l'inverse
    expect(calls, containsAllInOrder(['PUT /recettes/c2/avis', 'PUT /semaines/2026-W40/recettes/c2', 'DELETE /recettes/c2/avis', 'PUT /semaines/2026-W40/recettes/c2']));
    expect(annuler().onPressed, isNull);
  });

  testWidgets('a full session of 10 cards ends with « Encore 10 », which deals the next ones', (tester) async {
    final calls = <String>[];
    final client = serveurCatalogue(
      calls,
      [],
      decouvrir: () => [for (var i = 0; i < 10; i++) duCatalogue('d$i', 'Recette $i')],
      semaine: semaineChoisie([recette]),
    );
    await ouvrirDecouvrir(tester, client);
    for (var i = 0; i < 10; i++) {
      await tester.tap(find.byTooltip('Passer'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Session terminée : tes goûts sont notés.'), findsOneWidget);
    await tester.tap(find.text('Encore 10'));
    await tester.pumpAndSettle();
    expect(find.text('1 sur 10'), findsOneWidget);
    expect(calls.where((c) => c.startsWith('GET /decouvrir')).length, 2);
  });

  testWidgets('a validated week leaves only Passer and J\'aime, and an empty deck says so', (tester) async {
    await ouvrirDecouvrir(tester, serveurCatalogue([], [], semaine: semaineAvecCourses()));
    expect(find.text('Plus de nouvelles recettes à découvrir pour l\'instant.'), findsOneWidget);
    await tester.tap(find.text('Retour aux recettes'));
    await tester.pumpAndSettle();
    expect(find.text('Découvrir des recettes'), findsOneWidget);
  });

  testWidgets('the like that completes the household\'s first match is celebrated by Cocotte, once', (tester) async {
    // Alex et Marie votent (téléphone), Emma non : le « J'aime » d'Alex fait le match
    final client = serveurCatalogue(
      [],
      [],
      recettes: [{...recette}, {...curry}, {...gratin}],
      decouvrir: () => [{...curry}, {...gratin}],
      semaine: semaineAvecCourses(),
    );
    await ouvrirDecouvrir(tester, client);
    expect(find.byTooltip('Cette semaine'), findsNothing);
    await tester.tap(find.byTooltip('J\'aime'));
    await tester.pumpAndSettle();
    expect(find.text('Premier match du foyer !'), findsOneWidget);
    expect(find.textContaining('Tout le foyer aime « Curry de pois chiches »'), findsOneWidget);
    await tester.tap(find.text('Super'));
    await tester.pumpAndSettle();
    // Marie n'a pas encore vu le gratin : un seul « J'aime », pas de match
    await tester.tap(find.byTooltip('J\'aime'));
    await tester.pumpAndSettle();
    expect(find.text('Premier match du foyer !'), findsNothing);

    await tester.tap(find.text('Retour aux recettes'));
    await tester.pumpAndSettle();
    expect(find.text('du foyer'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Text && w.semanticsLabel == 'Aimée par tout le foyer'), findsOneWidget);
    expect(find.text('Alex aime'), findsOneWidget);
  });

  testWidgets('leaving Découvrir after a like fills the week to prepare, the next one when this one is planned; passes alone change nothing', (tester) async {
    final calls = <String>[];
    final client = serveurCatalogue(
      calls,
      [],
      recettes: [{...recette}, {...curry}, {...gratin}],
      decouvrir: () => [{...gratin}, {...curry}],
      semaine: semaineAvecCourses(),
      routes: {'POST /semaines/2026-W41/completer': (_) => json({...semaineChoisie([gratin]), 'semaine': '2026-W41', 'ajoutees': ['Gratin de courge']})},
    );
    await ouvrirDecouvrir(tester, client);
    await tester.tap(find.byTooltip('Passer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.endsWith('/completer')), isEmpty);

    await tester.tap(find.text('Découvrir des recettes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('J\'aime'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /semaines/2026-W41/completer'));
    expect(find.text('Ajoutée à ta semaine : Gratin de courge.'), findsOneWidget);
  });
}
