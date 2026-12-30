import 'dart:convert';

import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/cuisine/bande_recettes.dart';
import 'package:batch_cooking/cuisine/minuteurs.dart';
import 'package:batch_cooking/cuisine/session.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/etapes.dart';
import 'fixtures/serveur.dart';

// Ce qui entoure l'étape : la bande des recettes, les changements de recette annoncés, et les minuteurs lisibles de loin.
void main() {
  final today = DateTime(2026, 9, 26);

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  Finder titre(String nom) => find.descendant(of: find.byType(AppBar), matching: find.text(nom));

  Future<void> ouvrir(WidgetTester tester, MockClient client) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(BatchApp(client: client, today: today));
    await tester.pumpAndSettle();
    await ouvrirSession(tester);
  }

  testWidgets('the recipe band shows every recipe with its progress, its timer and the other cook, and one tap switches', (tester) async {
    final handle = tester.ensureSemantics();
    final session = [
      {
        ...etape([
          ['Cuire la sauce tomate.'],
        ], pour: ['dinde'], fait: true),
        'par': 'Marie',
        'le': '2026-09-26T10:00:00Z',
      },
      etape([
        ['Cuire la dinde.'],
      ], pour: ['dinde']),
      etape([
        ['Laver la salade.'],
      ], pour: ['salade']),
    ];
    await ouvrir(tester, fakeServer([], withWeek: true, today: today, orchestree: session));
    // l'autre cuisinier est sur la dinde : on propose la salade
    expect(titre('Salade grecque'), findsOneWidget);
    String label(int n) => tester.getSemantics(find.byKey(ValueKey('cuisine-recette-$n'))).label;
    expect(label(1), 'Dinde tomate, étapes faites : 1 sur 2, avec Marie');
    expect(label(2), 'Salade grecque, étapes faites : 0 sur 1');
    expect(find.text('Marie'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('cuisine-recette-1'))).height, greaterThanOrEqualTo(48));
    await tester.tap(find.byKey(const ValueKey('cuisine-recette-1')));
    await tester.pumpAndSettle();
    expect(titre('Dinde tomate'), findsOneWidget);
    expect(find.textContaining('Étape 2 sur 2'), findsOneWidget);
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('launching a cooking moves to another recipe with a snackbar, and « Rester » comes back to the launched step', (tester) async {
    final handle = tester.ensureSemantics();
    await ouvrir(tester, fakeServer([], withWeek: true, today: today));
    await tester.tap(find.text('Lancer 15 min'));
    await tester.pumpAndSettle();
    expect(titre('Salade grecque'), findsOneWidget);
    expect(find.text('Tu passes à Salade grecque'), findsOneWidget);
    expect(tester.getSemantics(find.byKey(const ValueKey('cuisine-recette-1'))).label, 'Dinde tomate, étapes faites : 0 sur 2, minuteur en cours');
    await tester.tap(find.text('Rester'));
    await tester.pumpAndSettle();
    expect(titre('Dinde tomate'), findsOneWidget);
    expect(find.textContaining('Étape 1 sur 2'), findsOneWidget);
    expect(find.textContaining('Pendant ce temps'), findsOneWidget);
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a running timer reads from afar, opens its recipe on tap, and a long press cancels it with an undo', (tester) async {
    final corps = <Map<String, Object?>>[];
    await ouvrir(tester, fakeServer([], withWeek: true, today: today, corps: corps));
    await tester.tap(find.text('Lancer 15 min'));
    await tester.pumpAndSettle();
    expect(find.text('15:00'), findsOneWidget);
    expect(tester.widget<Text>(find.text('15:00')).style?.fontFeatures, contains(const FontFeature.tabularFigures()));
    // plus de petite croix : l'annulation passe par l'appui long
    expect(find.byType(InputChip), findsNothing);
    expect(titre('Salade grecque'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('cuisine-recette-1')));
    await tester.pumpAndSettle();
    expect(titre('Dinde tomate'), findsOneWidget);

    await tester.longPress(find.byKey(const ValueKey('cuisine-recette-1')));
    await tester.pumpAndSettle();
    expect(find.text('Minuteur annulé'), findsOneWidget);
    expect(find.text('15:00'), findsNothing);
    await tester.tap(find.widgetWithText(SnackBarAction, 'Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('15:00'), findsWidgets);
    final relance = corps.where((c) => c.containsKey('POST /semaines/2026-W40/minuteurs')).last.values.single as Map;
    // sa fin telle quelle, quelle que soit l'heure du téléphone
    expect([relance['plat'], relance['etape'], relance['minutes'], relance['fin']], ['dinde', 1, 15, today.add(const Duration(minutes: 15)).toIso8601String()]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a rung timer stays without blinking, and « Arrêter » finishes its step and brings its recipe back', (tester) async {
    final serveur = fakeServer([], withWeek: true, today: today);
    await ouvrir(
      tester,
      MockClient((r) async {
        final reponse = await relayer(serveur, r);
        if (!r.url.path.startsWith('/semaines/2026-W40') || r.url.path.contains('/session/')) return reponse;
        // la cuisson a déjà sonné : fin juste avant maintenant
        final corps = jsonDecode(reponse.body) as Map<String, dynamic>;
        for (final m in (corps['minuteurs'] as List? ?? const [])) {
          (m as Map)['fin'] = today.subtract(const Duration(seconds: 1)).toIso8601String();
        }
        return json(corps, reponse.statusCode);
      }),
    );
    await tester.tap(find.text('Lancer 15 min'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Dinde tomate étape 1 : terminé'), findsOneWidget);
    expect(find.descendant(of: find.byType(BandeauMinuteurs), matching: find.byType(AnimatedOpacity)), findsNothing);
    final arreter = find.widgetWithText(FilledButton, 'Arrêter');
    expect(tester.getSize(arreter).height, greaterThanOrEqualTo(56));
    await tester.tap(arreter);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Dinde tomate étape 1 : terminé'), findsNothing);
    expect(titre('Dinde tomate'), findsOneWidget);
    expect(find.textContaining('Étape 2 sur 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a recipe cooked on its own evening comes after the session ones in the band, with its evening', (tester) async {
    final handle = tester.ensureSemantics();
    final plats = parJourDeCuisson([
      {'id': 'raclette', 'nom': 'Raclette', 'jour_cuisson': 5},
      {'id': 'dinde', 'nom': 'Dinde tomate'},
      {'id': 'lentilles', 'nom': 'Lentilles', 'jour_cuisson': 1},
    ]);
    expect(plats.map((p) => p['id']), ['dinde', 'lentilles', 'raclette']);
    final a = Avancee(
      steps: [
        for (final id in ['raclette', 'dinde', 'lentilles'])
          etape([
            ['Cuire.'],
          ], pour: [id]),
      ],
      plats: plats,
      minuteurs: const [],
      moi: null,
      horloge: () => today,
      enAttente: (_) => const {},
    );
    expect(a.proposee(), 'dinde');
    final soirs = {1: 'dimanche soir', 5: 'jeudi soir'};
    await tester.pumpWidget(
      MaterialApp(
        home: AppScope(state: AppState(Api(), espace: 'e', onLogout: () {}, today: today), child: Scaffold(
          body: BandeRecettes(a: a, actif: 'dinde', onChoisir: (_) {}, quand: (p) => soirs[p['jour_cuisson']]),
        )),
      ),
    );
    String label(int n) => tester.getSemantics(find.byKey(ValueKey('cuisine-recette-$n'))).label;
    expect([label(1), label(3)], ['Dinde tomate, étapes faites : 0 sur 1', 'Raclette, jeudi soir, étapes faites : 0 sur 1']);
    expect(find.text('dimanche soir'), findsOneWidget);
    handle.dispose();
  });
}
