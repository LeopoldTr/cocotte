
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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
    expect(calls, isEmpty);

    // l'erreur s'en va dès qu'on tape
    await tester.enterText(find.widgetWithText(TextField, 'Ton prénom'), 'Alex');
    await tester.pump();
    expect(find.text('Indique ton prénom'), findsNothing);
    await tester.tap(find.text('Créer le foyer'));
    await tester.pumpAndSettle();
    expect(corps.first, {
      'POST /foyers': {'membre': 'Alex'},
    });
    expect(await jetonAffiche(), 'tok');
    expect(find.text('Étape 1/8'), findsOneWidget);
    expect(find.text('Qui mange à la maison ?'), findsOneWidget);
  });

  testWidgets('the questionnaire adds people without a phone and saves each diet answer at once', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls, corps: corps, moi: nouveauFoyer()), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(find.text('Étape 1/8'), findsOneWidget);
    expect(find.text('Alex (toi)'), findsOneWidget);

    await tester.tap(find.text('Ajouter une personne'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Ajouter'));
    await tester.pumpAndSettle();
    expect(find.text('Indique son prénom'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Prénom'), 'Emma');
    await tester.pump();
    expect(find.text('Indique son prénom'), findsNothing);
    await tester.tap(find.text('Enfant'));
    await tester.tap(find.widgetWithText(FilledButton, 'Ajouter'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'POST /membres': {
        'nom': 'Emma',
        'profil': {'part': 0.5},
      },
    });
    // insécables : le résumé ne se coupe qu'entre deux éléments
    expect(find.text('Enfant\u00a0· mange de tout\u00a0· 10\u00a0repas par semaine'), findsOneWidget);

    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
    expect(find.text('Régimes et allergies'), findsOneWidget);
    // dit une fois pour tout le foyer, pas sous chaque personne
    expect(find.textContaining('toute la session de cuisine'), findsOneWidget);
    final lait = find.descendant(of: find.widgetWithText(Card, 'Emma'), matching: find.widgetWithText(FilterChip, 'Lait'));
    await tester.ensureVisible(lait);
    await tester.pumpAndSettle();
    await tester.tap(lait);
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /membres/m2': {
        'profil': {
          'allergenes': ['lait'],
        },
      },
    });
    await tester.tap(find.descendant(of: find.widgetWithText(Card, 'Alex (toi)'), matching: find.text('Végé')));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /membres/m1': {
        'profil': {'regime': 'vegetarien'},
      },
    });

    // le retour Android revient à l'étape précédente, où les réponses sont déjà là
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Étape 1/8'), findsOneWidget);
    expect(find.text('Enfant\u00a0· mange de tout\u00a0· allergies\u00a0: lait\u00a0· 10\u00a0repas par semaine'), findsOneWidget);
    expect(find.text('Adulte\u00a0· végétarien\u00a0· 10\u00a0repas par semaine'), findsOneWidget);
  });

  testWidgets('the meals step totals the weekly portions from each grid, and the questionnaire resumes where it was left', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({'questionnaire-etape': 3});
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer([], corps: corps, moi: nouveauFoyer([alex(), emma()])), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(find.text('Étape 4/8'), findsOneWidget);
    // 10 repas pour un adulte, 10 demi-portions pour un enfant
    expect(find.text('15 portions par semaine'), findsOneWidget);

    await tester.tap(find.descendant(of: find.widgetWithText(Card, 'Emma'), matching: find.text('Seulement le soir')));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /membres/m3': {
        'profil': {
          'repas': [null, 'maison', null, 'maison', null, 'maison', null, 'maison', null, 'maison', null, null, null, null],
        },
      },
    });
    // 10 + 5 × ½ = 12,5
    expect(find.text('13 portions par semaine'), findsOneWidget);

    // une case passe de Maison à À emporter, puis à « — » (pas concerné)
    final moi = find.widgetWithText(Card, 'Alex (toi)');
    expect(find.text('Micro-ondes sur place'), findsNothing);
    await tester.tap(find.descendant(of: moi, matching: find.text('Maison')).first);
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
    expect(find.text('Micro-ondes sur place'), findsOneWidget);
    expect(find.text('13 portions par semaine'), findsOneWidget);
    await tester.tap(find.descendant(of: moi, matching: find.text('À emporter')));
    await tester.pumpAndSettle();
    // 9 + 2,5 = 11,5
    expect(find.text('12 portions par semaine'), findsOneWidget);
    expect(find.text('Micro-ondes sur place'), findsNothing);

    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
    expect(find.text('Tes courses'), findsOneWidget);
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
    expect(find.text('Ton organisation'), findsOneWidget);
    // le jour de session a son propre écran
    expect(find.text('Sam.'), findsNothing);
    await tester.tap(find.text('À 1'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /foyer/reglages': {'cuisiniers': 1},
    });
    final budget = find.widgetWithText(TextField, 'Budget par semaine');
    await tester.enterText(budget, '5000');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Entre 1 et 1000\u00a0€'), findsOneWidget);
    expect(corps.last, {
      'PUT /foyer/reglages': {'cuisiniers': 1},
    });
    await tester.enterText(budget, '80');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /foyer/reglages': {'budget_max': 80},
    });
    expect(find.text('Entre 1 et 1000\u00a0€'), findsNothing);

    // « Suivant » pendant la saisie : le champ disparaît encore actif, sa valeur part quand même
    await tester.enterText(find.widgetWithText(TextField, 'Durée max de la session'), '200');
    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /foyer/reglages': {'session_max_min': 200},
    });
    expect(find.text('Rappels et invitation'), findsOneWidget);
    await tester.tap(find.text('Activer les rappels'));
    await tester.pumpAndSettle();
    expect(rappels.demandes, 1);
    expect(find.text('Rappels activés'), findsOneWidget);
    await tester.tap(find.text('Inviter quelqu\'un'));
    await tester.pumpAndSettle();
    expect(partages, [invitation]);

    await tester.tap(find.text('Terminer'));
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

  testWidgets('joining with a spaced lowercase code lets me claim my profile, the other phone being disconnected after confirming', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    final calls = <String>[];
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls, corps: corps), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rejoindre un foyer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Code d\'invitation'), 'abcd efgh');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'POST /foyers/personnes': {'code': 'abcd efgh'},
    });
    expect(find.text('Qui es-tu ?'), findsOneWidget);
    // Alex et Marie ont déjà l'app, Emma pas encore
    expect(find.text('connecté sur un autre téléphone'), findsNWidgets(2));
    expect(find.descendant(of: find.widgetWithText(ListTile, 'Emma'), matching: find.byIcon(LucideIcons.baby)), findsOneWidget);
    expect(find.byIcon(LucideIcons.baby), findsOneWidget);

    await tester.tap(find.text('Alex'));
    await tester.pumpAndSettle();
    expect(find.text('Ce profil est utilisé sur un autre téléphone, qui sera déconnecté.'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains('POST /foyers/rejoindre')));
    await tester.tap(find.text('Alex'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('C\'est moi'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'POST /foyers/rejoindre': {'code': 'abcd efgh', 'membre': 'm1'},
    });
    expect(await jetonAffiche(), 'tok2');
    expect(find.text('Bienvenue Alex !'), findsOneWidget);

    await tester.tap(find.text('Végé'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /membres/m1': {
        'profil': {'regime': 'vegetarien'},
      },
    });
    await tester.tap(find.text('C\'est parti'));
    await tester.pumpAndSettle();
    expect(find.text('Semaine du 28 sept.'), findsOneWidget);
  });

  testWidgets('an unknown code is explained under the form, and a newcomer joins with a first name', (tester) async {
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer([], corps: corps), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rejoindre un foyer'));
    await tester.pumpAndSettle();
    final code = find.widgetWithText(TextField, 'Code d\'invitation');
    await tester.enterText(code, 'ZZZ');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(find.text('code d\'invitation inconnu'), findsOneWidget);

    await tester.enterText(code, 'ABCDEFGH');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Je ne suis pas dans la liste'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rejoindre le foyer'));
    await tester.pumpAndSettle();
    expect(find.text('Indique ton prénom'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Ton prénom'), 'Sam');
    await tester.pump();
    expect(find.text('Indique ton prénom'), findsNothing);
    await tester.tap(find.text('Rejoindre le foyer'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'POST /foyers/rejoindre': {'code': 'ABCDEFGH', 'nom': 'Sam'},
    });
    expect(find.text('Bienvenue Sam !'), findsOneWidget);
  });

  testWidgets('an invitation link opens the join screen with its code filled in, and back still leads home', (tester) async {
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer([], corps: corps), today: DateTime(2026, 9, 26), codeInvitation: 'ABCDEFGH'));
    await tester.pumpAndSettle();
    expect(find.text('Rejoindre un foyer'), findsOneWidget);
    expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Code d\'invitation')).controller!.text, 'ABCDEFGH');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'POST /foyers/personnes': {'code': 'ABCDEFGH'},
    });
    expect(find.text('Je ne suis pas dans la liste'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Code d\'invitation'), findsOneWidget, reason: 'qui → code');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Créer notre foyer'), findsOneWidget);
  });

  testWidgets('without network, joining says so in French under the form', (tester) async {
    await tester.pumpWidget(BatchApp(client: MockClient((_) async => throw http.ClientException('hors ligne')), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rejoindre un foyer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Code d\'invitation'), 'ABCDEFGH');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(find.text('Pas de connexion, réessaie plus tard.'), findsOneWidget);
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
