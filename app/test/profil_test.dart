
import 'package:batch_cooking/main.dart';
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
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

  testWidgets('under each « ne mange pas » and « préfère éviter » term, a profile shows what it catches in the catalogue', (tester) async {
    tester.view.physicalSize = const Size(1200, 9000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final handle = tester.ensureSemantics();
    final termes = <String?>[];
    final serveur = fakeServer(
      [],
      moi: moiFixture(
        membres: [
          alex(),
          marie(),
          personne(
            'm3',
            'Emma',
            telephone: false,
            profil: {'part': 0.5},
            preferences: {
              'exclus': ['champignons'],
              'a_eviter': ['coriandre fraîche'],
            },
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async {
          if (r.url.path == '/catalogue/correspondances') termes.add(r.url.queryParameters['terme']);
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
    expect(find.text('Dans le catalogue : champignon de Paris, shiitaké'), findsOneWidget);
    expect(find.text('Aucun ingrédient du catalogue : l\'IA en tiendra compte'), findsOneWidget);
    await accessible(tester);

    await tester.tap(find.text('Ajouter un goût'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'porc');
    await tester.tap(find.widgetWithText(FilledButton, 'Ajouter'));
    await tester.pumpAndSettle();
    // une longue liste s'arrête à huit articles
    expect(
      find.text(
        'Dans le catalogue : côte de porc, échine de porc, escalope de porc, filet mignon de porc, lardon fumé, jambon blanc, jambon cru, chair à saucisse et 3 autres',
      ),
      findsOneWidget,
    );
    // chaque terme n'est demandé qu'une fois, malgré les reconstructions de la page
    expect(termes, ['champignons', 'coriandre fraîche', 'porc']);
    handle.dispose();
  });

  testWidgets('ticking an allergen keeps every chip in place and shows it otherwise than by color', (tester) async {
    tester.view.physicalSize = const Size(1236, 6000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    await tester.pumpWidget(BatchApp(client: fakeServer([]), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('personne-emma')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Modifier les allergies de Emma'));
    await tester.pumpAndSettle();
    final cases = [for (final a in ['lait', 'fruits_a_coque', 'mollusques']) find.byKey(ValueKey('allergie-emma-$a'))];
    final avant = [for (final c in cases) tester.getRect(c)];
    await tester.tap(cases.first);
    await tester.pumpAndSettle();
    expect([for (final c in cases) tester.getRect(c)], avant);
    // la case passe à l'encre et le dit ; le bouton reprend la liste en toutes lettres
    expect([for (final c in cases) tester.widget<Semantics>(c).properties.checked], [true, false, false]);
    expect(find.text('C\'est noté : lait'), findsOneWidget);
  });

  testWidgets('each meal cell is where TalkBack says it is', (tester) async {
    // les jours plus étroits qu'une case, comme sur un téléphone avec la vraie police
    tester.view.physicalSize = const Size(2400, 6000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({'questionnaire-etape': 3});
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(BatchApp(client: fakeServer([], moi: nouveauFoyer([alex()])), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    void verifier() {
      for (final label in ['Lundi midi', 'Lundi soir', 'Vendredi midi', 'Vendredi soir']) {
        final node = tester.getSemantics(find.bySemanticsLabel(label));
        var rect = node.rect;
        for (SemanticsNode? n = node; n != null; n = n.parent) {
          if (n.transform != null) rect = MatrixUtils.transformRect(n.transform!, rect);
        }
        final ratio = tester.view.devicePixelRatio;
        final visible = tester.getRect(find.descendant(of: find.bySemanticsLabel(label), matching: find.byType(Material)).first);
        expect(Rect.fromLTRB(rect.left / ratio, rect.top / ratio, rect.right / ratio, rect.bottom / ratio), visible, reason: label);
      }
    }

    verifier();
    // après un changement, la grille se reconstruit
    await tester.tap(find.bySemanticsLabel('Lundi soir'));
    await tester.pumpAndSettle();
    verifier();
    handle.dispose();
  });

  testWidgets('a profile saves itself: choices at once, text after a pause, and nothing is lost on Android back', (tester) async {
    tester.view.physicalSize = const Size(1200, 9000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer([], corps: corps), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('personne-emma')));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Modifier les allergies de Emma'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('allergie-emma-lait')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('C\'est noté : lait'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /membres/m3': {
        'profil': {
          'allergenes': ['lait'],
        },
      },
    });

    await tester.enterText(find.byType(TextField), 'Petit appétit le soir');
    await tester.pump(const Duration(milliseconds: 200));
    expect(corps.last.keys.single, 'PUT /membres/m3');
    expect((corps.last.values.single as Map).keys, ['profil']);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /membres/m3': {
        'preferences': {'notes': 'Petit appétit le soir'},
      },
    });

    // une note encore en attente part en quittant la page
    await tester.enterText(find.byType(TextField), 'Rien de trop épicé');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /membres/m3': {
        'preferences': {'notes': 'Rien de trop épicé'},
      },
    });

    await tester.tap(find.byKey(const ValueKey('personne-emma')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Changer le prénom de Emma'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Emma-Rose');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /membres/m3': {'nom': 'Emma-Rose'},
    });
    expect(find.text('Emma-Rose'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Emma-Rose\. .*mange de tout.*lait.*10.repas par semaine$')), findsOneWidget);
  });

  testWidgets('the profile of someone else with a phone is read only', (tester) async {
    tester.view.physicalSize = const Size(1200, 9000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer([], corps: corps), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('personne-marie')));
    await tester.pumpAndSettle();
    expect(find.text('Marie modifie son profil depuis son téléphone.'), findsOneWidget);
    expect(find.text('coriandre fraîche'), findsOneWidget);
    expect(find.byTooltip('Retirer coriandre fraîche'), findsNothing);
    expect(find.byTooltip('Modifier les allergies de Marie'), findsNothing);
    expect(find.text('Ajouter un goût'), findsNothing);
    await tester.tap(find.text('vegan'));
    await tester.pumpAndSettle();
    expect(corps.where((c) => c.keys.single.startsWith('PUT /membres')), isEmpty);
  });

  testWidgets('logging out of this phone keeps my profile in the household, after a confirmation that gives the code', (tester) async {
    tester.view.physicalSize = const Size(1200, 9000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compte et données'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Se déconnecter de ce téléphone'));
    await tester.pumpAndSettle();
    expect(find.text('Ton profil reste dans le foyer. Pour revenir, choisis «\u00a0Rejoindre un foyer\u00a0» avec le code ABCDEFGH.'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Se déconnecter'));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /moi/deconnexion'));
    expect(await jetonAffiche(), isNull);
    expect(find.text('Créer notre foyer'), findsOneWidget);
  });

  testWidgets('leaving the household removes me from it and brings back the welcome screen', (tester) async {
    tester.view.physicalSize = const Size(1200, 9000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compte et données'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitter le foyer'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Quitter'));
    await tester.pumpAndSettle();
    expect(calls, contains('DELETE /membres/m1'));
    expect(await jetonAffiche(), isNull);
    expect(find.text('Créer notre foyer'), findsOneWidget);
  });

  testWidgets('deleting the household erases it after a confirmation and brings back the welcome screen', (tester) async {
    tester.view.physicalSize = const Size(1200, 9000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compte et données'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer le foyer et ses données'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains('DELETE /foyer')));
    await tester.tap(find.text('Supprimer le foyer et ses données'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Supprimer'));
    await tester.pumpAndSettle();
    expect(calls, contains('DELETE /foyer'));
    expect(await jetonAffiche(), isNull);
    expect(find.text('Créer notre foyer'), findsOneWidget);
    expect(find.text('Foyer supprimé, avec toutes ses données.'), findsOneWidget);
  });
}
