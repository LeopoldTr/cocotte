// L'étape se lit jusqu'au bout sans défiler : c'est la cocotte qui laisse la place.
import 'package:batch_cooking/cuisine/cuisine_page.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/cuisine.dart';
import 'fixtures/etapes.dart';
import 'fixtures/goldens.dart';

void main() {
  // les vraies lettres : celles des tests sont plus larges
  preparerGoldens('cuisine_tient_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> ouvrir(WidgetTester tester, List<List<Object>> gestes, Size taille) async {
    ecran(tester, taille);
    final etapes = [etape(gestes, pour: ['dahl'], min: 15)];
    await tester.pumpWidget(BatchApp(client: serveurCuisine(etapes: etapes, minuteurs: []), today: dimanche));
    await tester.pumpAndSettle();
    ouvrirCuisine(tester.element(find.byType(NavigationBar)));
    await tester.pumpAndSettle();
  }

  // entière, au-dessus des flèches
  void lisible(WidgetTester tester, String texte) {
    final fin = tester.getRect(find.textContaining(texte, findRichText: true).last);
    expect(fin.bottom, lessThanOrEqualTo(tester.getRect(find.byTooltip('Étape suivante')).top), reason: texte);
  }

  testWidgets('the end of a step that starts with a long list is read without scrolling, on a small phone too', (tester) async {
    final gestes = [
      <Object>['Préparer les ingrédients : lentilles corail, tomates en dés, épinards frais, oignon jaune, ail et lait de coco.'],
      <Object>['Saler avec ', dose(5, 'g'), ' de ', ingredient('sel'), '.'],
    ];
    for (final taille in const [Size(360, 640), Size(360, 740), Size(411, 914)]) {
      await ouvrir(tester, gestes, taille);
      lisible(tester, 'Saler avec');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('with many doses, their list tightens so that the last sentence shows', (tester) async {
    await ouvrir(tester, [
      <Object>['Mélanger ', dose(3, 'cs'), ' de ', ingredient('sauce soja'), ', ', dose(2, 'cs'), ' de ', ingredient('miel'), ', ', dose(40, 'g'), ' de ', ingredient('gingembre'), ' et ', dose(1, 'cc'), ' de ', ingredient('piment en flocons'), '.'],
      <Object>['Mariner le porc avec.'],
    ], const Size(360, 800));
    lisible(tester, 'Mariner le porc');
  });

  testWidgets('a step longer than the screen still scrolls to its end', (tester) async {
    await ouvrir(tester, [
      for (var i = 0; i < 9; i++) <Object>['Remuer doucement, puis laisser reposer sans couvrir, tour $i.'],
      <Object>['Saler avec ', dose(5, 'g'), ' de ', ingredient('sel'), '.'],
    ], const Size(360, 640));
    await tester.drag(find.textContaining('tour 0', findRichText: true).last, const Offset(0, -2000), warnIfMissed: false);
    await tester.pumpAndSettle();
    lisible(tester, 'Saler avec');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the message about the step just done hides neither the next one nor its button', (tester) async {
    ecran(tester, const Size(360, 740));
    final etapes = [
      etape([<Object>['Rincer le riz.']], pour: ['dahl']),
      etape([
        <Object>['Verser ', dose(300, 'g'), ' de ', ingredient('lentilles corail'), ' et ', dose(400, 'ml'), ' de ', ingredient('lait de coco'), '.'],
        <Object>['Couvrir, puis laisser mijoter à feu doux en remuant de temps en temps.'],
        <Object>['Saler avec ', dose(5, 'g'), ' de ', ingredient('sel'), '.'],
      ], pour: ['dahl']),
    ];
    await tester.pumpWidget(BatchApp(client: serveurCuisine(etapes: etapes, minuteurs: []), today: dimanche));
    await tester.pumpAndSettle();
    ouvrirCuisine(tester.element(find.byType(NavigationBar)));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('etape-terminee'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    final message = tester.getRect(find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first);
    expect(tester.getRect(find.textContaining('Saler avec', findRichText: true).last).bottom, lessThanOrEqualTo(message.top));
    // ni les flèches
    expect(message.bottom, lessThanOrEqualTo(tester.getRect(find.byTooltip('Étape précédente')).top));
  });
}
