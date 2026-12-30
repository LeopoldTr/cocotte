// « Toutes nos recettes », d'où l'on ajoute un plat à la semaine : l'allergie se lit avant d'ajouter, et la dernière ligne se lit en entier.
import 'package:batch_cooking/main.dart';
import 'package:batch_cooking/recettes/bibliotheque.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/foyer.dart';
import 'fixtures/goldens.dart';
import 'fixtures/plan.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('the sheet names who cannot eat a dish, only on that dish, and ends above the gesture bar', (tester) async {
    ecran(tester, const Size(360, 740));
    tester.view.padding = const FakeViewPadding(bottom: 96);
    tester.view.viewPadding = const FakeViewPadding(bottom: 96);
    final serveur = serveurPlan(semaineAChoisir());
    final client = MockClient((r) async => switch ('${r.method} ${r.url.path}') {
      'GET /moi' => json({...moiFixture(), 'membres': [alex(), personne('m3', 'Lina', telephone: false, profil: {'part': .5, 'allergenes': ['arachides']})]}),
      'GET /recettes' => json([
        for (var i = 0; i < 12; i++) {...recette, 'id': 'p$i', 'nom': 'Plat $i', 'etiquettes': {'allergenes': <String>[], 'inconnus': <String>[]}},
        {...recette, 'id': 'z', 'nom': 'Nouilles aux cacahuètes', 'etiquettes': {'allergenes': ['arachides'], 'inconnus': <String>[]}},
      ]),
      _ => await relayer(serveur, r),
    });
    await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 26, 20)));
    await tester.pumpAndSettle();
    await toutesNosRecettes(tester);
    final feuille = find.ancestor(of: find.byType(RecetteTile), matching: find.byType(Scrollable)).first;
    await tester.fling(feuille, const Offset(0, -3000), 3000);
    await tester.pumpAndSettle();
    await tester.fling(feuille, const Offset(0, -3000), 3000);
    await tester.pumpAndSettle();
    final mention = find.descendant(of: find.byType(RecetteTile), matching: find.textContaining('pas pour Lina'));
    expect(mention, findsOneWidget);
    final ligne = find.widgetWithText(RecetteTile, 'Nouilles aux cacahuètes');
    expect(find.descendant(of: ligne, matching: mention), findsOneWidget);
    expect(tester.getRect(ligne).bottom, lessThanOrEqualTo(740 - 48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('with the keyboard open, the dishes found stay above it', (tester) async {
    ecran(tester, const Size(360, 740));
    final serveur = serveurPlan(semaineAChoisir());
    final client = MockClient((r) async => switch ('${r.method} ${r.url.path}') {
      'GET /recettes' => json([for (var i = 0; i < 40; i++) {...recette, 'id': 'p$i', 'nom': 'Plat $i'}]),
      _ => await relayer(serveur, r),
    });
    await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 26, 20)));
    await tester.pumpAndSettle();
    await toutesNosRecettes(tester);
    await tester.tap(find.widgetWithText(TextField, 'Rechercher'));
    const clavier = 300.0;
    tester.view.viewInsets = FakeViewPadding(bottom: clavier * tester.view.devicePixelRatio);
    addTearDown(tester.view.reset);
    await tester.enterText(find.widgetWithText(TextField, 'Rechercher'), 'plat 3');
    await tester.pumpAndSettle();
    final deuxieme = find.widgetWithText(RecetteTile, 'Plat 30');
    expect(tester.getRect(deuxieme).bottom, lessThanOrEqualTo(740 - clavier));

    // le clavier refermé, la feuille se tire de nouveau vers le bas
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(tester.getRect(deuxieme).bottom, lessThanOrEqualTo(740));
    expect(tester.takeException(), isNull);
  });
}
