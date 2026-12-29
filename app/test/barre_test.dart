// La barre du bas flotte sur les quatre onglets : la même partout, sans jamais cacher la dernière ligne ni un bouton.
import 'package:batch_cooking/core/barre.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/goldens.dart';
import 'fixtures/plan.dart';
import 'fixtures/serveur.dart';

void main() {
  preparerGoldens('barre_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  final mardi = DateTime(2026, 9, 29, 18, 40);

  Future<void> ouvrir(WidgetTester tester, http.Client client, Onglet o) async {
    await tester.pumpWidget(BatchApp(client: client, today: mardi));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('onglet-${o.name}')));
    await tester.pumpAndSettle();
  }

  // l'encre de la barre, sans ses marges
  Rect barre(WidgetTester tester) => tester.getRect(find.byType(NavigationBar));

  // ce qui se touche dans la page, une fois tout en bas
  Iterable<Rect> touchables(WidgetTester tester) => [
    for (final e in find.byWidgetPredicate((w) => w is InkWell && w.onTap != null || w is ButtonStyleButton && w.enabled).hitTestable(at: Alignment.topCenter).evaluate())
      if (e.findAncestorWidgetOfExactType<BarreOnglets>() == null) tester.getRect(find.byWidget(e.widget)),
  ];

  for (final (nom, taille, texte, sombre) in [('360 dp', const Size(360, 740), 1.0, false), ('200 %, sombre', const Size(360, 740), 2.0, true), ('320 dp, 200 %', const Size(320, 640), 2.0, false)]) {
    for (final o in Onglet.values) {
      testWidgets('scrolled to its end, ${o.name} leaves nothing under the bar, $nom', (tester) async {
        ecran(tester, taille, texte: texte, sombre: sombre);
        // la barre de gestes d'Android
        tester.view.padding = const FakeViewPadding(bottom: 48);
        tester.view.viewPadding = const FakeViewPadding(bottom: 48);
        await ouvrir(tester, serveurPlan(), o);
        final place = barre(tester);
        expect(place.bottom, lessThanOrEqualTo(taille.height - 24));
        expect(place.left, greaterThanOrEqualTo(16));
        final liste = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable().first;
        final position = tester.state<ScrollableState>(liste).position;
        // une liste paresseuse découvre sa longueur en avançant
        for (var i = 0; i < 40 && position.extentAfter > 0; i++) {
          position.jumpTo(position.maxScrollExtent);
          await tester.pumpAndSettle();
        }
        expect(position.extentAfter, 0);
        for (final r in touchables(tester)) {
          expect(r.bottom, lessThanOrEqualTo(place.top + 1), reason: '$r sous la barre $place');
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('without network, the retry button of each tab stays above the bar', (tester) async {
    ecran(tester, const Size(360, 640));
    final coupe = MockClient((_) async => throw http.ClientException('hors ligne'));
    await ouvrir(tester, coupe, Onglet.courses);
    expect(tester.getRect(find.widgetWithText(FilledButton, 'Réessayer')).bottom, lessThan(barre(tester).top));
  });

  testWidgets('the keyboard pushes the bar away and the page stops at it', (tester) async {
    ecran(tester, const Size(360, 640));
    await ouvrir(tester, serveurPlan(), Onglet.recettes);
    tester.view.viewInsets = const FakeViewPadding(bottom: 560);
    await tester.showKeyboard(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(TextField)).bottom, lessThan(360));
    // le clavier la recouvre : elle ne remonte pas avec lui
    expect(barre(tester).top, greaterThan(360));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the bar keeps its place and its size from one tab to the next', (tester) async {
    ecran(tester, const Size(360, 740));
    await ouvrir(tester, serveurPlan(), Onglet.semaine);
    final place = barre(tester);
    for (final o in Onglet.values) {
      await tester.tap(find.byKey(ValueKey('onglet-${o.name}')));
      await tester.pumpAndSettle();
      expect(barre(tester), place);
    }
  });

  for (final (largeur, langue) in [(320.0, 'fr'), (360.0, 'fr'), (320.0, 'en')]) {
    testWidgets('each tab name fits on one line with the largest text, $largeur dp, $langue', (tester) async {
      ecran(tester, Size(largeur, 640), texte: 2, langue: langue);
      final handle = tester.ensureSemantics();
      await ouvrir(tester, serveurPlan(), Onglet.recettes);
      for (final e in find.descendant(of: find.byType(NavigationBar), matching: find.byType(Text)).evaluate()) {
        expect(tester.getSize(find.byWidget(e.widget)).height, lessThan(26), reason: '${(e.widget as Text).data}');
      }
      await accessible(tester);
      handle.dispose();
    });
  }
}
