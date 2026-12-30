import 'dart:convert';

import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/foyer/foyer.dart';
import 'package:batch_cooking/main.dart';
import 'package:batch_cooking/semaine/semaine_page.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/foyer.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('the household screen keeps rare things one tap away, tells the recent activity and offers to remove only who can be', (tester) async {
    tester.view.physicalSize = const Size(1200, 9000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    // l'objectif du mois : tenir son budget, semaine après semaine
    expect(find.text('Septembre dans le budget'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == '1 semaine sur 4 dans le budget ce mois-ci'), findsOneWidget);
    expect(find.text('12,50\u00a0€ sous le budget'), findsOneWidget);
    expect(find.text('Noter la dépense'), findsOneWidget);
    // une assiette par personne, son résumé lu par TalkBack
    expect(find.bySemanticsLabel(RegExp(r'^Alex \(toi\)\. .*mange de tout.*10.repas par semaine$')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Emma\. .*mange de tout.*10.repas par semaine$')), findsOneWidget);
    // deux adultes et une enfant, midi et soir en semaine
    expect(find.text('par semaine, pour 25 portions'), findsOneWidget);
    // ce qui sert rarement attend derrière une ligne
    for (final rare in ['Supprimer le foyer et ses données', 'Rappels sur ce téléphone', 'Place au congélateur', 'Marie a rejoint le foyer', 'Changer le code']) {
      expect(find.text(rare), findsNothing, reason: rare);
    }

    await tester.tap(find.text('Quoi de neuf'));
    await tester.pumpAndSettle();
    expect(find.text('Alex a ajouté Emma'), findsOneWidget);
    // l'heure pour les six derniers jours, la date au-delà
    expect(find.text('Marie a rejoint le foyer'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^sam\.\u00a0\d\d:\d\d$')), findsNWidgets(2));
    expect(find.text('Marie a modifié les réglages : budget'), findsOneWidget);
    expect(find.text('19\u00a0sept.'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // « Retirer » vit dans le profil, seulement pour qui peut l'être
    await tester.tap(find.byKey(const ValueKey('personne-marie')));
    await tester.pumpAndSettle();
    expect(find.text('Retirer Marie du foyer'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('personne-alex')));
    await tester.pumpAndSettle();
    expect(find.text('Retirer Alex du foyer'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('personne-emma')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retirer Emma du foyer'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Retirer'));
    await tester.pumpAndSettle();
    expect(calls, contains('DELETE /membres/m3'));
    expect(find.byType(FoyerPage), findsOneWidget);
    expect(find.text('Emma'), findsNothing);
  });

  testWidgets('inviting shares the install link with the code, and a new code needs a confirmation', (tester) async {
    tester.view.physicalSize = const Size(1200, 9000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    final partages = <String>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls), today: DateTime(2026, 9, 26), partager: (texte) async => partages.add(texte)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inviter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Envoyer le lien'));
    await tester.pumpAndSettle();
    expect(partages, [invitation]);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Compte et données'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Changer le code'));
    await tester.pumpAndSettle();
    expect(find.text('L\'ancien code ne marchera plus ; les personnes déjà dans le foyer restent connectées.'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains('POST /foyer/code')));
    await tester.tap(find.text('Changer le code'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Changer le code'));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /foyer/code'));
    expect(find.text('Code actuel : NOUVEAU1'), findsOneWidget);
  });

  testWidgets('household settings save on each change, and numbers once validated and within bounds', (tester) async {
    tester.view.physicalSize = const Size(1200, 9000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer([], corps: corps), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();

    // le budget sur la page Foyer, le reste dans « Organisation »
    await tester.tap(find.bySemanticsLabel(RegExp('par semaine, pour 25 portions')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '12a0');
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '120');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /foyer/reglages': {'budget_max': 120},
    });

    await tester.tap(find.byKey(const ValueKey('foyer-organisation')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Baisser le budget'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('choix-jour-session-vendredi')));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /foyer/reglages': {'jour_session': 5},
    });

    // la durée se règle par demi-heures, ou se tape en la touchant ; une valeur hors bornes est expliquée sous le champ
    await tester.tap(find.bySemanticsLabel(RegExp('^On s\'arrête au bout de')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '5');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Entre 30 et 600\u00a0min'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '180');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /foyer/reglages': {'session_max_min': 180},
    });

    // la place au congélateur est facultative : vider le champ l'efface
    final congelateur = find.widgetWithText(TextField, 'Place au congélateur');
    await tester.enterText(congelateur, '30');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /foyer/reglages': {'congelateur': 30},
    });
    await tester.enterText(congelateur, '');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /foyer/reglages': {'congelateur': null},
    });

    // le retour Android en pleine saisie n'efface rien
    await tester.enterText(congelateur, '12');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /foyer/reglages': {'congelateur': 12},
    });
    // la page Foyer résume la session à jour
    expect(find.text('Notre vendredi'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^3.h de cuisine au plus.*12.boîtes au congélateur\.$')), findsOneWidget);
  });

  testWidgets('a change the server never got is undone on screen and explained', (tester) async {
    tester.view.physicalSize = const Size(1200, 9000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final serveur = fakeServer([]);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async => r.method == 'PUT' ? throw http.ClientException('hors ligne') : relayer(serveur, r)),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('personne-emma')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Modifier les allergies de Emma'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('allergie-emma-lait')));
    await tester.pumpAndSettle();
    expect(find.text('Pas de connexion, réessaie plus tard.'), findsOneWidget);
    expect(tester.widget<Semantics>(find.byKey(const ValueKey('allergie-emma-lait'))).properties.checked, isFalse);
  });

  testWidgets('profile changes reach the server one after the other, in the order they were made', (tester) async {
    tester.view.physicalSize = const Size(1200, 9000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final serveur = fakeServer([]);
    final recus = <Object?>[];
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async {
          if (r.method == 'PUT') {
            recus.add(jsonDecode(r.body));
            // une réponse lente : la suivante ne doit pas la doubler
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          return relayer(serveur, r);
        }),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('personne-emma')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Modifier les allergies de Emma'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('allergie-emma-lait')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('allergie-emma-soja')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(recus, hasLength(1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(recus, [
      {
        'profil': {
          'allergenes': ['lait'],
        },
      },
      {
        'profil': {
          'allergenes': ['lait', 'soja'],
        },
      },
    ]);
  });

  testWidgets('a value saved while leaving the household screen survives the refresh that follows', (tester) async {
    tester.view.physicalSize = const Size(1200, 9000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final serveur = fakeServer([]);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async {
          final reponse = await relayer(serveur, r);
          // /moi est lu avant l'enregistrement fait en quittant l'écran, et répond après
          if (r.url.path == '/moi') await Future<void>.delayed(const Duration(seconds: 1));
          return reponse;
        }),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Baisser le budget'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(AppScope.of(tester.element(find.byType(SemainePage))).reglages['budget_max'], 95);
    // rouvert avant que l'actualisation de l'ouverture réponde
    await tester.tap(find.text('Foyer').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining(RegExp(r'^95.€$')), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('learned ingredients can be matched to a CIQUAL food from the household tab', (tester) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await toucherDansFoyer(tester, find.text('sriracha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sauce barbecue, préemballée'));
    await tester.pumpAndSettle();
    expect(calls, contains('PUT /ingredients/sriracha'));
    expect(calls.where((c) => c == 'GET /catalogue').length, 2);
  });

  testWidgets('the monthly goal asks for the spend of a planned week and sends it in euros', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls, corps: corps), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await toucherDansFoyer(tester, find.text('Noter la dépense'));
    await tester.pumpAndSettle();
    expect(find.text('Combien as-tu dépensé\u00a0?'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '92,40');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(corps.last, {'PUT /semaines/2026-W37/depense': {'montant': 92.4}});
    // le bilan est relu après la saisie
    expect(calls.where((c) => c == 'GET /progression').length, 2);
  });
}
