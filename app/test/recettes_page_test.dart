import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('the Recettes tab lists every recipe, searchable, and opening one offers to add it while the week is not validated', (tester) async {
    await ouvrirAvec(tester, semaineAvecAlertes());
    await tester.tap(find.text('Recettes').first);
    await tester.pumpAndSettle();
    expect(find.text('Dinde tomate'), findsOneWidget);
    expect(find.text('Tofu satay'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Rechercher'), 'dinde');
    await tester.pumpAndSettle();
    expect(find.text('Dinde tomate'), findsOneWidget);
    expect(find.text('Tofu satay'), findsNothing);

    await tester.tap(find.text('Dinde tomate'));
    await tester.pumpAndSettle();
    expect(find.text('Dans ma semaine : 4 portions'), findsOneWidget);
  });

  testWidgets('once the week is validated, a recipe opened from the Recettes tab offers no way to add it', (tester) async {
    await ouvrirAvec(tester, semaineAvecCourses());
    await tester.tap(find.text('Recettes').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dinde tomate'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dans ma semaine'), findsNothing);
  });

  testWidgets('the filters narrow the list, with Découvrir always offered', (tester) async {
    await ouvrirAvec(tester, semaineAvecAlertes());
    await tester.tap(find.text('Recettes').first);
    await tester.pumpAndSettle();
    expect(find.text('Créer une recette'), findsNothing);

    await tester.tap(find.text('Filtres'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'Végétarien'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voir 1 recette'));
    await tester.pumpAndSettle();
    expect(find.text('Dinde tomate'), findsNothing);
    expect(find.text('Tofu satay'), findsOneWidget);
    await tester.tap(find.byTooltip('Retirer le filtre Végétarien'));
    await tester.pumpAndSettle();

    // Découvrir est toujours là : le catalogue se découvre hors de toute semaine (decouvrir_test.dart)
    expect(find.text('Découvrir des recettes'), findsOneWidget);
  });

  testWidgets('once the search is scrolled out of view, a button brings the list back to the top', (tester) async {
    final fiches = [for (var i = 0; i < 40; i++) {...recette, 'id': 'r$i', 'nom': 'Recette $i'}];
    await ouvrirAvec(tester, semaineAvecAlertes(), fiches: fiches);
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    await tester.tap(find.text('Recettes').first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Revenir en haut').hitTestable(), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, -1500));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Rechercher'), findsNothing);
    await tester.tap(find.byTooltip('Revenir en haut'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Rechercher'), findsOneWidget);
    expect(find.byTooltip('Revenir en haut').hitTestable(), findsNothing);
  });
}
