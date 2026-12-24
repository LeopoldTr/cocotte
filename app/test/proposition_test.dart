import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/catalogue.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

final curry = duCatalogue('c1', 'Curry de pois chiches');
final gratin = duCatalogue('c2', 'Gratin de courge', avis: [{'membre': 'Marie', 'avis': 'aime'}], avisFoyer: 'a_convaincre');
final soupe = duCatalogue('c3', 'Soupe de lentilles');

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('an empty week opens on a proposed week, without LLM, and « Remplacer » swaps a dish for one of its alternatives', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    final calls = <String>[];
    final corps = <Map<String, Object?>>[];
    var semaine = semaineVide('2026-W40');
    final client = serveurCatalogue(
      calls,
      corps,
      recettes: [{...recette}, curry, gratin, soupe],
      routes: {
        // le serveur garde la semaine : une relecture rend la dernière proposition
        'GET /semaines/2026-W40': (_) => json(semaine),
        'POST /semaines/2026-W40/proposer': (_) => json(semaine = semaineChoisie([curry, gratin])),
        'GET /semaines/2026-W40/remplacer/c1': (_) => json([soupe]),
        'POST /semaines/2026-W40/remplacer/c1': (_) => json(semaine = semaineChoisie([soupe, gratin])),
      },
    );
    await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /semaines/2026-W40/proposer'));
    expect(find.text('Semaine proposée : 2 plats. Remplace ceux qui ne te tentent pas.'), findsOneWidget);
    // chaque plat choisi propose « Remplacer », lu avec le nom du plat
    expect(find.descendant(of: carte('Curry de pois chiches'), matching: find.text('Remplacer')), findsOneWidget);
    expect(find.bySemanticsLabel('Remplacer : Gratin de courge'), findsOneWidget);
    // une recette aimée par un seul du foyer se reconnaît dans la semaine
    expect(find.descendant(of: carte('Gratin de courge'), matching: find.text('Marie aime')), findsOneWidget);
    expect(find.descendant(of: carte('Curry de pois chiches'), matching: find.textContaining('aime')), findsNothing);
    await accessible(tester);

    await tester.tap(find.descendant(of: carte('Curry de pois chiches'), matching: find.text('Remplacer')));
    await tester.pumpAndSettle();
    expect(find.text('Remplacer Curry de pois chiches'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('Soupe de lentilles')));
    await tester.pumpAndSettle();
    expect(corps.last, {'POST /semaines/2026-W40/remplacer/c1': {'par': 'c3'}});
    expect(find.text('Curry de pois chiches remplacée par Soupe de lentilles'), findsOneWidget);
    expect(find.descendant(of: carte('Soupe de lentilles'), matching: find.text('Remplacer')), findsOneWidget);
    expect(find.descendant(of: carte('Curry de pois chiches'), matching: find.text('Remplacer')), findsNothing);
  });

  testWidgets('a craving chip recomposes the proposed week, and « Plus léger » re-sorts the replacements', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    final calls = <String>[];
    final corps = <Map<String, Object?>>[];
    final envies = [
      {'id': 'reconfortant', 'libelle': 'Réconfortant'},
      {'id': 'frais_leger', 'libelle': 'Frais et léger'},
    ];
    var remplacements = 0;
    var semaine = {...semaineVide('2026-W40'), 'envies': envies};
    final client = serveurCatalogue(
      calls,
      corps,
      recettes: [{...recette}, curry, gratin, soupe],
      routes: {
        'GET /semaines/2026-W40': (_) => json(semaine),
        'POST /semaines/2026-W40/proposer': (_) => json(semaine = {...semaineChoisie([curry, gratin]), 'envies': envies}),
        'GET /semaines/2026-W40/remplacer/c1': (_) => json(remplacements++ == 0 ? [gratin] : [soupe]),
      },
    );
    await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(find.text('Envie de quoi cette semaine ?'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Réconfortant'));
    await tester.pumpAndSettle();
    expect(corps.last, {'POST /semaines/2026-W40/proposer': {'envie': 'reconfortant'}});
    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Réconfortant')).selected, isTrue);
    await accessible(tester);

    await tester.tap(find.descendant(of: carte('Curry de pois chiches'), matching: find.text('Remplacer')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Gratin de courge')), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Plus léger'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.startsWith('GET /semaines/2026-W40/remplacer/c1')), ['GET /semaines/2026-W40/remplacer/c1', 'GET /semaines/2026-W40/remplacer/c1?envie=frais_leger']);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Soupe de lentilles')), findsOneWidget);
  });

  testWidgets('the proposal says how many dishes are kept for the lunchbox', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    var semaine = semaineVide('2026-W40');
    final client = serveurCatalogue(
      [],
      [],
      recettes: [{...recette}, curry, gratin],
      routes: {
        'GET /semaines/2026-W40': (_) => json(semaine),
        'POST /semaines/2026-W40/proposer': (_) => json({...(semaine = semaineChoisie([curry, gratin])), 'pour_les_boites': ['c1', 'c2']}),
      },
    );
    await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(find.text('Semaine proposée : 2 plats, dont 2 plats pour les boîtes. Remplace ceux qui ne te tentent pas.'), findsOneWidget);
  });

  testWidgets('a dish with no alternative that fits says so', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    final client = serveurCatalogue(
      [],
      [],
      recettes: [{...recette}, curry],
      semaine: semaineChoisie([curry]),
      routes: {'GET /semaines/2026-W40/remplacer/c1': (_) => json(<Object>[])},
    );
    await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: carte('Curry de pois chiches'), matching: find.text('Remplacer')));
    await tester.pumpAndSettle();
    expect(find.text('Aucune autre recette ne tient dans ta semaine.'), findsOneWidget);
  });

  testWidgets('when no week fits, the message comes with the assistant ideas as a way out, and goes once they arrive', (tester) async {
    final calls = <String>[];
    var ajoutees = false;
    // le faux serveur répond 422 à proposer : une seule recette au foyer
    await tester.pumpWidget(BatchApp(client: serveurCatalogue(calls, [], routes: {'GET /semaines/2026-W40': (_) => json(ajoutees ? semaineAvecAlertes() : semaineVide('2026-W40'))}), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(find.text('aucune semaine ne tient avec tes recettes et le catalogue : demande des idées à ton assistant'), findsOneWidget);
    expect(find.text('Pas encore d\'idées pour cette semaine.'), findsNothing);
    await tester.tap(find.text('Idées de ton assistant'));
    await tester.pumpAndSettle();
    expect(find.text('Ton assistant'), findsWidgets);
    await tester.scrollUntilVisible(find.textContaining('2026-W40'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.textContaining('Demande-lui les recettes de la semaine du'), findsOneWidget);
    expect(find.textContaining('2026-W40'), findsOneWidget);
    ajoutees = true;
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('aucune semaine ne tient'), findsNothing);
    expect(find.text('Dinde tomate'), findsOneWidget);
    expect(find.text('Idées de ton assistant'), findsOneWidget);
  });

  testWidgets('a week that already has ideas is not proposed over', (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(client: serveurCatalogue(calls, [], semaine: semaineAvecAlertes()), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains('POST /semaines/2026-W40/proposer')));
  });
}
