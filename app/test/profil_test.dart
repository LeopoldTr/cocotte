
import 'package:batch_cooking/main.dart';
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'fixtures/foyer.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('under each « ne mange pas » and « préfère éviter » term, a profile shows what it catches in the catalogue', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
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
    await tester.tap(find.text('Emma'));
    await tester.pumpAndSettle();
    expect(find.text('Dans le catalogue : champignon de Paris, shiitaké'), findsOneWidget);
    expect(find.text('Aucun ingrédient du catalogue : l\'IA en tiendra compte'), findsOneWidget);
    await accessible(tester);

    await tester.tap(find.byTooltip('Ajouter à « Emma ne mange pas »'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nom'), 'porc');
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
    await tester.tap(find.text('Emma'));
    await tester.pumpAndSettle();
    final puces = [for (final a in ['Lait', 'Fruits à coque', 'Mollusques']) find.widgetWithText(FilterChip, a)];
    final avant = [for (final p in puces) tester.getRect(p)];
    await tester.tap(puces.first);
    await tester.pumpAndSettle();
    expect([for (final p in puces) tester.getRect(p)], avant);
    expect(find.descendant(of: puces.first, matching: find.byIcon(LucideIcons.squareCheck)), findsOneWidget);
    expect(find.descendant(of: puces[1], matching: find.byIcon(LucideIcons.square)), findsOneWidget);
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
      for (final label in ['Lundi midi', 'Lundi soir', 'Dimanche midi', 'Dimanche soir']) {
        final node = tester.getSemantics(find.bySemanticsLabel(label));
        var rect = node.rect;
        for (SemanticsNode? n = node; n != null; n = n.parent) {
          if (n.transform != null) rect = MatrixUtils.transformRect(n.transform!, rect);
        }
        final ratio = tester.view.devicePixelRatio;
        // la case et sa marge de 2 dp
        final visible = tester.getRect(find.descendant(of: find.bySemanticsLabel(label), matching: find.byType(Material)).first).inflate(2);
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
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer([], corps: corps), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Emma'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilterChip, 'Lait'));
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /membres/m3': {
        'profil': {
          'allergenes': ['lait'],
        },
      },
    });

    await tester.enterText(find.widgetWithText(TextField, 'Notes'), 'Petit appétit le soir');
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

    await tester.enterText(find.widgetWithText(TextField, 'Prénom'), 'Emma-Rose');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(corps.last, {
      'PUT /membres/m3': {'nom': 'Emma-Rose'},
    });
    expect(find.text('Emma-Rose'), findsOneWidget);
    expect(find.byTooltip('Enfant\u00a0· mange de tout\u00a0· allergies\u00a0: lait\u00a0· 10\u00a0repas par semaine'), findsOneWidget);
  });

  testWidgets('the profile of someone else with a phone is read only', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer([], corps: corps), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marie'));
    await tester.pumpAndSettle();
    expect(find.text('Marie modifie son profil depuis son téléphone.'), findsOneWidget);
    expect(find.widgetWithText(Chip, 'coriandre fraîche'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'coriandre fraîche'), findsNothing);
    await tester.tap(find.widgetWithText(FilterChip, 'Lait'));
    await tester.pumpAndSettle();
    expect(corps.where((c) => c.keys.single.startsWith('PUT /membres')), isEmpty);
  });

  testWidgets('logging out of this phone keeps my profile in the household, after a confirmation that gives the code', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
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
    expect(find.text('Ton profil reste dans le foyer. Pour revenir, choisis « Rejoindre un foyer » avec le code ABCDEFGH.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Se déconnecter'));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /moi/deconnexion'));
    expect(await const FlutterSecureStorage().read(key: 'jeton'), isNull);
    expect(find.text('Créer notre foyer'), findsOneWidget);
  });

  testWidgets('leaving the household removes me from it and brings back the welcome screen', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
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
    await tester.tap(find.widgetWithText(FilledButton, 'Quitter'));
    await tester.pumpAndSettle();
    expect(calls, contains('DELETE /membres/m1'));
    expect(await const FlutterSecureStorage().read(key: 'jeton'), isNull);
    expect(find.text('Créer notre foyer'), findsOneWidget);
  });

  testWidgets('deleting the household erases it after a confirmation and brings back the welcome screen', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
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
    await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
    await tester.pumpAndSettle();
    expect(calls, contains('DELETE /foyer'));
    expect(await const FlutterSecureStorage().read(key: 'jeton'), isNull);
    expect(find.text('Créer notre foyer'), findsOneWidget);
    expect(find.text('Foyer supprimé, avec toutes ses données.'), findsOneWidget);
  });
}
