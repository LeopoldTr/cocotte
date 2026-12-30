// La bande du total se détache de la barre du bas, un message flotte de sa largeur, une semaine passée vide remplit l'écran.
import 'package:batch_cooking/core/barre.dart';
import 'package:batch_cooking/core/ecran_vide.dart';
import 'package:batch_cooking/core/ui.dart';
import 'package:batch_cooking/main.dart';
import 'package:batch_cooking/semaine/barre_choix.dart';
import 'package:batch_cooking/semaine/choix.dart';
import 'package:batch_cooking/semaine/idees.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/goldens.dart';
import 'fixtures/plan.dart';
import 'fixtures/serveur.dart';

void main() {
  preparerGoldens('retouches_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  Material fondDe(WidgetTester tester, Type dans) => tester.widget(find.descendant(of: find.byType(dans), matching: find.byType(Material)).first);
  Rect barre(WidgetTester tester) => tester.getRect(find.descendant(of: find.byType(BarreOnglets), matching: find.byType(Material)).first);

  for (final (nom, taille, texte, sombre) in [('360 dp', const Size(360, 740), 1.0, false), ('200 %, dark', const Size(360, 740), 2.0, true), ('320 dp, 200 %', const Size(320, 640), 2.0, false)]) {
    testWidgets('the total stands out from the bottom bar and stays readable, $nom', (tester) async {
      ecran(tester, taille, texte: texte, sombre: sombre);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(BatchApp(client: serveurPlan(semaineAChoisir(choisis: {'dahl', 'chili', 'tajine', 'patate'})), today: DateTime(2026, 9, 26, 20)));
      await tester.pumpAndSettle();
      expect(fondDe(tester, BarreChoix).color, isNot(fondDe(tester, BarreOnglets).color));
      final bouton = find.descendant(of: find.byType(BarreChoix), matching: find.byType(FilledButton));
      expect(tester.getRect(bouton).bottom, lessThan(barre(tester).top));
      await accessible(tester);
      handle.dispose();
    });

    testWidgets('a message shows above the total, never over it, and follows from tab to tab, $nom', (tester) async {
      ecran(tester, taille, texte: texte, sombre: sombre);
      await tester.pumpWidget(BatchApp(client: serveurPlan(semaineAChoisir(choisis: {'dahl', 'chili', 'tajine', 'patate'})), today: DateTime(2026, 9, 26, 20)));
      await tester.pumpAndSettle();
      final bande = tester.getRect(find.byType(BarreChoix));
      retirerAvecAnnuler(tester.element(find.byType(Choix)), '2026-W40', 'dahl', 'Dahl de lentilles corail', 6, (_) {});
      await tester.pumpAndSettle();
      final message = tester.getRect(find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first);
      expect(message.bottom, lessThanOrEqualTo(bande.top));
      expect(message.bottom, greaterThan(bande.top - 24));
      expect((message.left, message.right), (barre(tester).left, barre(tester).right));
      expect(find.text('Annuler').hitTestable(), findsOneWidget);
      // d'un onglet à l'autre, il reste, juste au-dessus de la barre
      await tester.tap(find.byKey(const ValueKey('onglet-recettes')));
      await tester.pump();
      await tester.pump();
      expect(tester.getRect(find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first).bottom, greaterThan(barre(tester).top - 24));
      expect(find.text('Annuler').hitTestable(), findsOneWidget);
    });

    testWidgets('a message floats as wide as the bottom bar, above it, $nom', (tester) async {
      ecran(tester, taille, texte: texte, sombre: sombre);
      await tester.pumpWidget(BatchApp(client: serveurPlan(), today: DateTime(2026, 9, 29, 18, 40)));
      await tester.pumpAndSettle();
      ScaffoldMessenger.of(tester.element(find.byType(NavigationBar))).showSnackBar(snack('Rien n\'a changé : la liste reste la même.', annuler: () {}));
      await tester.pumpAndSettle();
      final message = tester.getRect(find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first);
      expect((message.left, message.right), (barre(tester).left, barre(tester).right));
      expect(message.bottom, lessThanOrEqualTo(barre(tester).top));
      expect(tester.takeException(), isNull);
    });

    testWidgets('an empty past week fills the screen and brings back to this week, $nom', (tester) async {
      ecran(tester, taille, texte: texte, sombre: sombre);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(BatchApp(client: serveurPlan(), today: DateTime(2026, 9, 29, 18, 40)));
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.bySemanticsIdentifier('semaine-precedente'));
        await tester.pumpAndSettle();
      }
      expect(find.byType(EcranVide), findsOneWidget);
      final bouton = find.widgetWithText(FilledButton, 'Revenir à cette semaine');
      expect(tester.getRect(bouton).bottom, lessThan(barre(tester).top));
      await accessible(tester);
      await tester.tap(bouton);
      await tester.pumpAndSettle();
      expect(find.byType(EcranVide), findsNothing);
      handle.dispose();
    });
  }
}
