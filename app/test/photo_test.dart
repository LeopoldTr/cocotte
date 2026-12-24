// La photo d'un plat dans sa cocotte : la bonne taille selon la place, les ingrédients dessinés sans photo, et l'annonce sur la fiche.
import 'package:batch_cooking/core/cocotte.dart';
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

  Iterable<String> photos(WidgetTester tester) => tester.widgetList<Image>(find.byType(Image)).map((i) => i.image).whereType<NetworkImage>().map((i) => i.url).where((u) => u.contains('/photos/'));

  Future<void> fiche(WidgetTester tester, {required bool photo}) async {
    await ouvrirAvec(
      tester,
      semaineAvecAlertes(),
      fiches: [
        {...recette, 'photo': photo},
      ],
    );
    await tester.tap(find.text('Recettes').first);
    await tester.pumpAndSettle();
  }

  testWidgets('a list asks for the small photo, the recipe page for the large one and says it is an illustration', (tester) async {
    await fiche(tester, photo: true);
    // une grande cocotte demande déjà la grande
    expect(photos(tester), contains(endsWith('/photos/r1-petite.webp')));
    await tester.tap(find.text('Dinde tomate').first);
    await tester.pumpAndSettle();
    expect(photos(tester).last, endsWith('/photos/r1.webp'));
    expect(find.text("Image d'illustration"), findsOneWidget);
  });

  testWidgets('without a photo the pot shows the drawn ingredients, asks for nothing and says nothing', (tester) async {
    await fiche(tester, photo: false);
    await tester.tap(find.text('Dinde tomate').first);
    await tester.pumpAndSettle();
    expect(photos(tester), isEmpty);
    expect(find.byType(IngredientsDessines), findsWidgets);
    expect(find.text("Image d'illustration"), findsNothing);
  });
}
