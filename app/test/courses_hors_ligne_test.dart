// Sans réseau, puis au retour : la liste de courses ne bouge pas sous le doigt, un toucher ne coche jamais la ligne voisine.
import 'package:batch_cooking/core/bandeaux.dart';
import 'package:batch_cooking/courses/ligne.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/courses.dart';
import 'fixtures/goldens.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  // où est chaque article à l'écran
  Map<String, double> places(WidgetTester tester) => {
    for (final e in find.byType(LigneArticle).hitTestable(at: Alignment.topCenter).evaluate()) (e.widget as LigneArticle).nom: tester.getTopLeft(find.byWidget(e.widget)).dy,
  };
  // la bande du bas en couvre certains : on compare ceux qu'on voit aux deux moments
  void memesPlaces(Map<String, double> avant, Map<String, double> apres) {
    final communs = avant.keys.where(apres.containsKey).toList();
    expect(communs, isNotEmpty);
    expect({for (final n in communs) n: apres[n]}, {for (final n in communs) n: avant[n]});
  }

  for (final (nom, taille, texte, vue, enBas) in [
    ('at the top', const Size(360, 1100), 1.0, 'rayon', false),
    ('by recipe', const Size(360, 1100), 1.0, 'recette', false),
    ('in large text', const Size(360, 2400), 2.0, 'rayon', false),
    ('scrolled to the very end', const Size(360, 640), 1.0, 'rayon', true),
  ]) {
    testWidgets('losing then finding the network never moves the shopping list, $nom', (tester) async {
      ecran(tester, taille, texte: texte);
      SharedPreferences.setMockInitialValues({'courses-vue': vue});
      var coupe = true;
      await tester.pumpWidget(BatchApp(client: serveurCourses(coursesPleines(), horsLigne: () => coupe), today: DateTime(2026, 9, 26, 10, 20)));
      await tester.pumpAndSettle();
      await allerAuxCourses(tester);
      final defilement = tester.state<ScrollableState>(find.descendant(of: find.byType(ListView).hitTestable(), matching: find.byType(Scrollable)).first).position;
      if (enBas) {
        defilement.jumpTo(defilement.maxScrollExtent);
        await tester.pumpAndSettle();
      }
      final avant = places(tester);
      final coche = avant.keys.first;
      await tester.tapAt(Offset(180, avant[coche]! + 20));
      await tester.pumpAndSettle();
      expect(find.byType(BandeauCoursesHorsLigne).hitTestable(), findsOneWidget);
      expect(estCoche(tester, coche), isTrue);
      memesPlaces(avant, places(tester));

      // tout en bas sans réseau, puis le réseau revient
      if (enBas) defilement.jumpTo(defilement.maxScrollExtent);
      await tester.pumpAndSettle();
      final pendant = places(tester);
      coupe = false;
      await tester.tap(find.bySemanticsIdentifier('courses-reessayer').hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(BandeauCoursesHorsLigne).hitTestable(), findsNothing);
      memesPlaces(pendant, places(tester));
      expect(tester.takeException(), isNull);

      // revenir sur l'onglet range ce qui est pris
      await tester.tap(find.byKey(const ValueKey('onglet-foyer')));
      await tester.pumpAndSettle();
      await allerAuxCourses(tester);
      expect(places(tester).keys, isNot(contains(coche)));
    });
  }
}
