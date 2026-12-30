// Choisir ses plats : ce qu'un allergène bloque, ce qui se dit avant l'ajout, et ce qui reste possible quand aucune semaine ne tient.
import 'dart:convert';

import 'package:batch_cooking/courses/depense.dart';
import 'package:batch_cooking/main.dart';
import 'package:batch_cooking/semaine/bande_aujourdhui.dart';
import 'package:batch_cooking/semaine/tuile_plat.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/plan.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  // [envois] reçoit chaque requête qui n'est pas un GET, avec son corps
  Future<void> ouvrir(WidgetTester tester, MockClient serveur, {List<String>? envois, DateTime? quand}) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    final client = MockClient((r) {
      if (r.method != 'GET') envois?.add('${r.method} ${r.url.path} ${r.body}');
      return relayer(serveur, r);
    });
    await tester.pumpWidget(BatchApp(client: client, today: quand ?? DateTime(2026, 9, 26, 20)));
    await tester.pumpAndSettle();
  }

  Future<void> toucher(WidgetTester tester, String id) async {
    await tester.ensureVisible(find.bySemanticsIdentifier(id).first);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier(id).first);
    await tester.pumpAndSettle();
  }

  const nouilles = 'Nouilles sautées au poulet';

  testWidgets('a dish with a household allergen blocks the week: the band names the allergen, and removes the dish', (tester) async {
    final envois = <String>[];
    var choisis = {'dahl', 'nouilles'};
    await ouvrir(
      tester,
      serveurPlan(null, {
        'GET /semaines/2026-W40': () => semaineAChoisir(choisis: choisis),
        'PUT /semaines/2026-W40/recettes/nouilles': () => semaineAChoisir(choisis: choisis = {'dahl'}),
      }),
      envois: envois,
    );
    expect(find.text('Marie est allergique aux arachides'), findsOneWidget);
    expect(find.text('«\u00a0$nouilles\u00a0» contient : cacahuète.'), findsOneWidget);
    // l'erreur du serveur est déjà dite par la bande : pas deux fois
    expect(find.textContaining('arachides : cacahuète ('), findsNothing);
    final bouton = find.widgetWithText(FilledButton, 'C\'est bon');
    expect(tester.widget<FilledButton>(bouton).onPressed, isNull);
    await toucher(tester, 'bloque-retirer');
    expect(envois.last, 'PUT /semaines/2026-W40/recettes/nouilles {"portions":0}');
    expect(find.bySemanticsIdentifier('bloque-retirer'), findsNothing);
    expect(tester.widget<FilledButton>(bouton).onPressed, isNotNull);
    // la phrase entière : jamais « sans arachides »
    expect(find.text('Marie est allergique aux arachides. Aucune arachide dans les ingrédients de tes plats choisis.'), findsOneWidget);
  });

  testWidgets('the blocking dish is replaced from the band', (tester) async {
    final envois = <String>[];
    await ouvrir(
      tester,
      serveurPlan(semaineAChoisir(choisis: {'dahl', 'nouilles'}), {
        'GET /semaines/2026-W40/remplacer/nouilles': () => [{...recette, 'id': 'ratatouille', 'nom': 'Ratatouille et quinoa'}],
        'POST /semaines/2026-W40/remplacer/nouilles': () => semaineAChoisir(choisis: {'dahl', 'ratatouille'}),
      }),
      envois: envois,
    );
    await toucher(tester, 'bloque-remplacer');
    await toucher(tester, 'alternative-ratatouille-et-quinoa');
    expect(envois.last, 'POST /semaines/2026-W40/remplacer/nouilles {"par":"ratatouille"}');
    expect(find.bySemanticsIdentifier('bloque-remplacer'), findsNothing);
  });

  testWidgets('an allergen is told on the tile before the dish is added, and adding it stays possible', (tester) async {
    final envois = <String>[];
    await ouvrir(tester, serveurPlan(semaineAChoisir(choisis: {'dahl'}), {'PUT /semaines/2026-W40/recettes/nouilles': () => semaineAChoisir(choisis: {'dahl', 'nouilles'})}), envois: envois);
    expect(find.descendant(of: carte(nouilles), matching: find.text('allergie de Marie : arachides (cacahuète)')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ajouter-nouilles')));
    await tester.pumpAndSettle();
    expect(envois.last, 'PUT /semaines/2026-W40/recettes/nouilles {"portions":6}');
  });

  testWidgets('when no week fits, the dishes can still be chosen by hand', (tester) async {
    final serveur = serveurPlan(semaineVide('2026-W40'));
    const erreur = {'erreurs': ['aucune semaine ne tient'], 'raison': 'le budget de 40 € est trop bas'};
    await ouvrir(tester, MockClient((r) async => r.url.path.endsWith('/proposer') ? json(erreur, 422) : relayer(serveur, r)));
    expect(find.textContaining('Le budget de 40 € est trop bas.'), findsOneWidget);
    await toucher(tester, 'choisir-moi-meme');
    // le plat déjà aimé attend dans la grille
    expect(find.byType(TuilePlat), findsOneWidget);
    expect(find.descendant(of: carte('Dahl de lentilles corail'), matching: find.text('aimé')), findsOneWidget);
    expect(find.text('Choisis tes plats'), findsOneWidget);
  });

  testWidgets('« Autre… » asks for the reason in words and sends it', (tester) async {
    final envois = <String>[];
    await ouvrir(tester, serveurPlan(semaineAChoisir(), {'DELETE /semaines/2026-W40/recettes/ratatouille': semaineAChoisir}), envois: envois);
    await ouvrirFeuille(tester, 'Ratatouille et quinoa');
    await tester.tap(find.text('Pas pour nous'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Autre…').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Trop de vaisselle');
    await tester.pumpAndSettle();
    await toucher(tester, 'raison-ok');
    expect(envois.last, 'DELETE /semaines/2026-W40/recettes/ratatouille ${jsonEncode({'raison': 'Trop de vaisselle'})}');
  });

  testWidgets('the freezer page says what to take out each evening, and that it is the plan', (tester) async {
    await ouvrir(tester, serveurPlan(), quand: DateTime(2026, 9, 29, 18, 40));
    await toucher(tester, 'congelateur');
    // jeudi : 1 portion à midi, 2,5 le soir
    expect(find.text('3,5 portions au congélateur'), findsOneWidget);
    expect(find.text('À sortir mercredi soir'), findsOneWidget);
    expect(find.text('pour jeudi'), findsOneWidget);
    expect(find.text('C\'est ce que prévoit le plan de la semaine, pas l\'inventaire de ton congélateur.'), findsOneWidget);
  });

  testWidgets('the spend band comes after today\'s meals', (tester) async {
    await ouvrir(tester, serveurPlan({...semainePleine(), 'depense_reelle': null}), quand: DateTime(2026, 9, 29, 11));
    final titre = find.descendant(of: find.byType(DepenseAttendue), matching: find.text('Combien as-tu dépensé\u00a0?'));
    expect(titre, findsOneWidget);
    expect(tester.getTopLeft(titre).dy, greaterThan(tester.getBottomLeft(find.byType(BandeAujourdhui)).dy - 1));
  });
}
