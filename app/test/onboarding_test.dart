
import 'package:batch_cooking/core/ui.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/espaces.dart';
import 'fixtures/foyer.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('creating a household asks only a first name, then opens the questionnaire without asking for ideas', (tester) async {
    final calls = <String>[];
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls, corps: corps), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(find.textContaining('la semaine on'), findsOneWidget);
    expect(find.textContaining('jeton'), findsNothing);

    await tester.tap(find.text('Créer notre foyer'));
    await tester.pumpAndSettle();
    // le retour Android revient à l'accueil au lieu de quitter l'app
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.textContaining('la semaine on'), findsOneWidget);
    await tester.tap(find.text('Créer notre foyer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Créer le foyer'));
    await tester.pumpAndSettle();
    expect(find.text('Indique ton prénom'), findsOneWidget);
    // un nœud à elle seule : TalkBack annonce l'erreur sans relire la page
    expect(find.bySemanticsLabel('Indique ton prénom'), findsOneWidget);
    expect(calls, isEmpty);

    // l'erreur s'en va dès qu'on tape
    await tester.enterText(find.byType(TextField).last, 'Alex');
    await tester.pump();
    expect(find.text('Indique ton prénom'), findsNothing);
    await tester.tap(find.text('Créer le foyer'));
    await tester.pumpAndSettle();
    expect(corps.first, {
      'POST /foyers': {'membre': 'Alex'},
    });
    expect(await jetonAffiche(), 'tok');
    expect(find.text('1 sur 8'), findsOneWidget);
    expect(find.text('Qui mange à\u00a0la\u00a0maison\u00a0?'), findsOneWidget);
  });

  testWidgets('the questionnaire adds people without a phone and saves each diet answer at once', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls, corps: corps, moi: nouveauFoyer()), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(find.text('1 sur 8'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Alex \(toi\), Adulte')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ajouter-personne')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Ajouter'));
    await tester.pumpAndSettle();
    expect(find.text('Indique son prénom'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Prénom'), 'Emma');
    await tester.pump();
    expect(find.text('Indique son prénom'), findsNothing);
    await tester.tap(find.text('enfant'));
    await tester.tap(find.widgetWithText(FilledButton, 'Ajouter'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'POST /membres': {
        'nom': 'Emma',
        'profil': {'part': 0.5},
      },
    });
    // son assiette : « enfant » se lit, le reste s'entend
    expect(find.text('enfant'), findsOneWidget);
    expect(find.bySemanticsLabel('Emma, Enfant\u00a0· mange de tout\u00a0· 10\u00a0repas par semaine'), findsOneWidget);

    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
    expect(find.text('Qui évite quoi\u00a0?'), findsOneWidget);
    expect(find.textContaining('toute la cuisine'), findsOneWidget);
    expect(find.textContaining('lis toujours la recette et l\'étiquette'), findsOneWidget);
    expect(find.text('Aucune allergie'), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('evite-emma')));
    await tester.pumpAndSettle();
    expect(find.text('Emma évite quoi\u00a0?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('allergie-emma-lait')));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /membres/m2': {
        'profil': {
          'allergenes': ['lait'],
        },
      },
    });
    await tester.tap(find.text('C\'est noté'));
    await tester.pumpAndSettle();
    expect(find.text('allergies\u00a0: lait'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('evite-alex')));
    await tester.pumpAndSettle();
    expect(find.text('Tu évites quoi\u00a0?'), findsOneWidget);
    await tester.tap(find.text('végé'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /membres/m1': {
        'profil': {'regime': 'vegetarien'},
      },
    });

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Végétarien'), findsOneWidget);

    // le retour Android revient à l'étape précédente, où les réponses sont déjà là
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('1 sur 8'), findsOneWidget);
    expect(find.bySemanticsLabel('Emma, Enfant\u00a0· mange de tout\u00a0· allergies\u00a0: lait\u00a0· 10\u00a0repas par semaine'), findsOneWidget);
    expect(find.bySemanticsLabel('Alex (toi), Adulte\u00a0· végétarien\u00a0· 10\u00a0repas par semaine'), findsOneWidget);
  });

  testWidgets('the meals step totals the weekly portions from each grid, and the questionnaire resumes where it was left', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({'questionnaire-etape': 3});
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer([], corps: corps, moi: nouveauFoyer([alex(), emma()])), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(find.text('4 sur 8'), findsOneWidget);
    // 10 repas pour un adulte, 10 demi-portions pour un enfant
    expect(find.text('15 portions par semaine, à\u00a02'), findsOneWidget);

    expect(find.text('Alex, tu manges où\u00a0?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('repas-de-emma')));
    await tester.pumpAndSettle();
    expect(find.text('Emma mange où\u00a0?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('repas-soir')));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /membres/m3': {
        'profil': {
          'repas': [null, 'maison', null, 'maison', null, 'maison', null, 'maison', null, 'maison', null, null, null, null],
        },
      },
    });
    // 10 + 5 × ½ = 12,5
    expect(find.text('13 portions par semaine, à\u00a02'), findsOneWidget);

    // un repas passe de maison à à emporter, puis à dehors
    await tester.tap(find.byKey(const ValueKey('repas-de-alex')));
    await tester.pumpAndSettle();
    expect(find.text('Pour réchauffer sur place'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('repas-lundi-midi')));
    await tester.pumpAndSettle();
    expect(((corps.last['PUT /membres/m1'] as Map)['profil'] as Map)['repas'], [
      'emporter',
      'maison',
      'maison',
      'maison',
      'maison',
      'maison',
      'maison',
      'maison',
      'maison',
      'maison',
      null,
      null,
      null,
      null,
    ]);
    expect(find.text('Pour réchauffer sur place'), findsOneWidget);
    expect(find.text('13 portions par semaine, à\u00a02'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('micro-ondes-non')));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /membres/m1': {
        'profil': {'micro_ondes': false},
      },
    });
    await tester.tap(find.byKey(const ValueKey('repas-lundi-midi')));
    await tester.pumpAndSettle();
    // 9 + 2,5 = 11,5
    expect(find.text('12 portions par semaine, à\u00a02'), findsOneWidget);
    expect(find.text('Pour réchauffer sur place'), findsNothing);

    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
    expect(find.text('Et les courses\u00a0?'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getInt(await cleAffichee('questionnaire-etape')), 4);
  });

  testWidgets('the last steps save the organisation, ask for reminders and invite, and finishing opens the taste deck then the proposed week', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({'questionnaire-etape': 6});
    final calls = <String>[];
    final corps = <Map<String, Object?>>[];
    final partages = <String>[];
    final rappels = FakeRappels();
    await tester.pumpWidget(
      BatchApp(
        client: fakeServer(calls, corps: corps, moi: nouveauFoyer()),
        today: DateTime(2026, 9, 26),
        rappels: rappels,
        partager: (texte) async => partages.add(texte),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Un dimanche à\u00a0ta\u00a0mesure'), findsOneWidget);
    // le jour de session a son propre écran
    expect(find.text('samedi'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('choix-cuisiniers-à-1')));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /foyer/reglages': {'cuisiniers': 1},
    });

    // toucher le budget l'ouvre en saisie, avec ses bornes
    await tester.tap(find.text(eurosRond(100)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '5000');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Entre 1 et 1000\u00a0€'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '80');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text(eurosRond(80)), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /foyer/reglages': {'budget_max': 80},
    });

    // deux crans de suite : un seul envoi, la dernière valeur
    final avant = corps.length;
    await tester.tap(find.byTooltip('Baisser le budget'));
    await tester.pump();
    await tester.tap(find.byTooltip('Baisser le budget'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(corps.sublist(avant), [
      {
        'PUT /foyer/reglages': {'budget_max': 70},
      },
    ]);

    // « Suivant » juste après un cran : le réglage part quand même
    await tester.tap(find.byTooltip('Cuisiner moins longtemps'));
    await tester.pump();
    expect(find.text('3\u00a0h\u00a030'), findsOneWidget);
    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /foyer/reglages': {'session_max_min': 210},
    });
    expect(find.text('La cocotte est\u00a0pleine\u00a0!'), findsOneWidget);
    await tester.tap(find.text('Activer les rappels'));
    await tester.pumpAndSettle();
    expect(rappels.demandes, 1);
    expect(find.text('Rappels activés'), findsOneWidget);
    expect(find.text('Quelqu\'un vient aussi\u00a0?'), findsOneWidget);
    await tester.tap(find.text('Envoyer le lien'));
    await tester.pumpAndSettle();
    expect(partages, [invitation]);

    await tester.tap(find.text('C\'est parti'));
    await tester.pumpAndSettle();
    expect(
      corps,
      anyElement(
        equals({
          'PUT /foyer/reglages': {'pret': true},
        }),
      ),
    );
    // le deck de goûts d'abord (vide ici : il s'efface), puis la semaine proposée, sans LLM
    expect(find.text('Semaine du 28 sept.'), findsOneWidget);
    expect(calls, containsAllInOrder(['GET /decouvrir', 'POST /semaines/2026-W40/proposer']));
  });

  testWidgets('what the others did since my last visit pops up, not my own changes', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({'evenement-vu': '2026-09-25T12:00:00.000Z'});
    await tester.pumpWidget(BatchApp(client: fakeServer([]), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    // mon ajout d'Emma est plus récent, mais c'est l'arrivée d'Marie qui est nouvelle pour moi
    expect(find.text('Marie a rejoint le foyer'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString(await cleAffichee('evenement-vu')), '2026-09-26T09:00:00.000Z');
  });

  testWidgets('a first launch only remembers where the news start', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    await tester.pumpWidget(BatchApp(client: fakeServer([]), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect((await SharedPreferences.getInstance()).getString(await cleAffichee('evenement-vu')), '2026-09-26T09:00:00.000Z');
  });
}
