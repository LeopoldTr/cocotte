import 'package:batch_cooking/recettes/recette_editor.dart';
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

    await tester.enterText(find.byType(TextField), 'dinde');
    await tester.pumpAndSettle();
    expect(find.text('Dinde tomate'), findsOneWidget);
    expect(find.text('Tofu satay'), findsNothing);

    await tester.tap(find.text('Dinde tomate'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Dans ma semaine : 4 portions'), findsOneWidget);
  });

  testWidgets('a search that stops finding anything keeps the keyboard, so the word can be finished', (tester) async {
    await ouvrirAvec(tester, semaineAvecAlertes());
    await tester.tap(find.text('Recettes').first);
    await tester.pumpAndSettle();
    await tester.showKeyboard(find.byType(TextField));
    final champ = tester.state(find.byType(EditableText));
    for (final debut in ['d', 'dx', 'dxy', 'd']) {
      tester.testTextInput.enterText(debut);
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(EditableText)), same(champ), reason: debut);
      expect(tester.testTextInput.isVisible, isTrue, reason: debut);
    }
  });

  testWidgets('once the week is validated, a recipe opened from the Recettes tab offers no way to add it', (tester) async {
    await ouvrirAvec(tester, semaineAvecCourses());
    await tester.tap(find.text('Recettes').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dinde tomate'));
    await tester.pumpAndSettle();
    expect(find.text('Dans ta semaine'), findsNothing);
    expect(find.text('Ajouter'), findsNothing);
  });

  testWidgets('the filters narrow the list, with Découvrir always offered', (tester) async {
    await ouvrirAvec(tester, semaineAvecAlertes());
    await tester.tap(find.text('Recettes').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filtres'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('végétarien'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voir 1 recette'));
    await tester.pumpAndSettle();
    expect(find.text('Dinde tomate'), findsNothing);
    expect(find.text('Tofu satay'), findsOneWidget);
    await tester.tap(find.text('végétarien'));
    await tester.pumpAndSettle();

    // Découvrir est toujours là : le catalogue se découvre hors de toute semaine (decouvrir_test.dart)
    expect(find.text('Découvrir des recettes'), findsOneWidget);
  });

  testWidgets('a recipe is created from the Recettes tab, and where a search finds nothing', (tester) async {
    await ouvrirAvec(tester, semaineAvecAlertes());
    await tester.tap(find.text('Recettes').first);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('creer-recette'));
    await tester.pumpAndSettle();
    expect(find.byType(RecetteEditor), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'dinde');
    await tester.pumpAndSettle();
    expect(find.text('Créer une recette'), findsNothing);
    await tester.enterText(find.byType(TextField), 'blanquette');
    await tester.pumpAndSettle();
    expect(find.text('Créer une recette'), findsOneWidget);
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
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.byTooltip('Revenir en haut'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byTooltip('Revenir en haut').hitTestable(), findsNothing);
  });
}
