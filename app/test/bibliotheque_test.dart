import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('the recipe library can be searched, sorts liked recipes first, and adding one can be undone', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final calls = <String>[];
    final likedRecette = {
      ...recette,
      'id': 'r3',
      'nom': 'Risotto',
      'notes': [
        {'membre': 'Alex', 'semaine': '2026-W39', 'note': 'top'},
      ],
    };
    final serveur = fakeServer(calls);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient(
          (r) async => switch ('${r.method} ${r.url.path}') {
            'GET /recettes' => json([recette, likedRecette]),
            _ => relayer(serveur, r),
          },
        ),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await toutesNosRecettes(tester);
    await tester.pumpAndSettle();
    final noms = tester
        .widgetList<ListTile>(find.descendant(of: find.byType(DraggableScrollableSheet), matching: find.byType(ListTile)))
        .map((t) => (((t.title! as Text).textSpan! as TextSpan).children!.first as TextSpan).text!.trim())
        .toList();
    expect(noms.indexOf('Risotto'), lessThan(noms.indexOf('Dinde tomate')));
    // le cœur dit « aimée » à la fois à l'œil et à TalkBack, comme sur la fiche recette
    expect(find.descendant(of: find.widgetWithText(ListTile, 'Dinde tomate').first, matching: find.byIcon(LucideIcons.heart)), findsNothing);
    expect(find.bySemanticsLabel(RegExp('aimée par le foyer')), findsOneWidget);

    final dansLaFeuille = find.descendant(of: find.byType(DraggableScrollableSheet), matching: find.textContaining('Risotto'));
    await tester.enterText(find.widgetWithText(TextField, 'Rechercher'), 'dinde');
    await tester.pumpAndSettle();
    expect(dansLaFeuille, findsNothing);
    expect(find.descendant(of: find.byType(DraggableScrollableSheet), matching: find.text('Dinde tomate')), findsOneWidget);

    await tester.tap(find.text('Dinde tomate'));
    await tester.pumpAndSettle();
    expect(calls, contains('PUT /semaines/2026-W40/recettes/r1'));
    expect(find.text('Ajoutée'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(calls.last, 'PUT /semaines/2026-W40/recettes/r1');
    handle.dispose();
  });

  testWidgets('a long liked name wraps the heart with its last word, not alone on its own line', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final longue = {
      ...recette,
      'id': 'r4',
      'nom': "Blanquette de veau à l'ancienne avec ses légumes de saison et sa sauce onctueuse",
      'notes': [
        {'membre': 'Alex', 'semaine': '2026-W39', 'note': 'top'},
      ],
    };
    final serveur = fakeServer([]);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient(
          (r) async => switch ('${r.method} ${r.url.path}') {
            'GET /recettes' => json([longue]),
            _ => relayer(serveur, r),
          },
        ),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await toutesNosRecettes(tester);
    await tester.pumpAndSettle();
    final tuile = find.descendant(of: find.byType(DraggableScrollableSheet), matching: find.byType(ListTile)).first;
    final titre = find.descendant(of: tuile, matching: find.byType(Text)).first;
    final icone = find.descendant(of: tuile, matching: find.byIcon(LucideIcons.heart));
    expect(icone, findsOneWidget);
    // le nom déborde sur plusieurs lignes : le test porte bien sur un retour à la ligne, pas sur une tuile qui tient en une ligne
    expect(tester.getSize(titre).height, greaterThan(30));
    // insécable oblige, le cœur suit son dernier mot au lieu de partir seul à gauche sur sa propre ligne
    expect(tester.getTopLeft(icone).dx - tester.getTopLeft(titre).dx, greaterThan(30));
  });
}
