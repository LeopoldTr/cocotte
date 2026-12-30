import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/catalogue.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

// Après l'édition d'une recette du menu validé, « Recalculer » dit pourquoi le plan ne se refait pas.
void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('recalculating after an edit shows the blocking errors of a refused plan', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    addTearDown(tester.view.reset);
    final calls = <String>[];
    const bloque = 'Dinde tomate : servie mardi midi, avant son soir de cuisson (mardi)';
    final client = serveurCatalogue(
      calls,
      [],
      recettes: [{...recette, 'etapes': [{'texte': 'Cuire.', 'min': 10}]}],
      semaine: semaineAvecCourses(),
      routes: {
        'PUT /recettes/r1': (_) => json({...recette, 'dans_semaine': true}),
        'POST /semaines/2026-W40/plan': (_) => json({
          'erreurs': [bloque],
        }, 409),
      },
    );
    await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recettes').last);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Dinde tomate', findRichText: true).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Modifier'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer la recette'));
    await tester.pumpAndSettle();
    // la semaine se relit tout de suite : un plat qui tient moins longtemps s'y voit sans tirer l'écran
    expect(calls.skip(calls.indexOf('PUT /recettes/r1')), contains('GET /semaines/2026-W40'));
    await tester.tap(find.text('Recalculer'));
    await tester.pumpAndSettle();
    expect(calls.last, 'POST /semaines/2026-W40/plan');
    expect(find.text(bloque), findsOneWidget);
  });
}
