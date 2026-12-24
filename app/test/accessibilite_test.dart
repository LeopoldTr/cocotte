
import 'package:batch_cooking/main.dart';
import 'package:batch_cooking/recettes/recette_detail.dart';
import 'package:batch_cooking/semaine/semaine_page.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/foyer.dart';
import 'fixtures/semaines.dart';
import 'fixtures/etapes.dart';
import 'fixtures/serveur.dart';

void main() {
  a11yTests();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });
}

void a11yTests() {
  // clair, sombre (contrastes) et texte à 200 % (rien ne déborde, cibles ≥ 48 dp) sur un téléphone de 412 dp
  for (final (sombre, texte) in [(false, 1.0), (true, 1.0), (false, 2.0)]) {
    for (final (tab, valide, orchestre) in [
      ('Semaine', false, false),
      ('Recette', false, false),
      ('Semaine', true, false),
      ('Courses', true, false),
      ('Cuisine', true, false),
      ('Cuisine', true, true),
      ('Foyer', true, false),
    ]) {
      final variante = '${valide ? '' : ' while choosing'}${orchestre ? ' with an orchestrated session' : ''}${sombre ? ' in dark mode' : ''}${texte > 1 ? ' at 200 % text' : ''}';
      testWidgets('the $tab screen meets the Android accessibility guidelines$variante', (tester) async {
        FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
        tester.view.physicalSize = const Size(412 * 3, 915 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        if (sombre) tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(BatchApp(client: fakeServer([], withWeek: valide, orchestree: orchestre ? orchestree() : null), today: DateTime(2026, 9, 26)));
        await tester.pumpAndSettle();
        if (!valide) {
          await toutesNosRecettes(tester);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Dinde tomate'));
          await tester.pumpAndSettle();
          expect(find.byType(SemainePage), findsOneWidget);
        }
        if (tab == 'Recette') {
          await tester.tap(find.byTooltip('Voir la recette, pas pour nous…'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Voir la recette'));
          await tester.pumpAndSettle();
          expect(find.byType(RecetteDetail), findsOneWidget);
        } else if (tab == 'Cuisine') {
          await ouvrirSession(tester);
        } else if (tab != 'Semaine') {
          await tester.tap(find.text(tab).last);
          await tester.pumpAndSettle();
        }
        // le parcours se fait en taille normale ; l'écran atteint est vérifié agrandi
        tester.platformDispatcher.textScaleFactorTestValue = texte;
        await tester.pumpAndSettle();
        await accessible(tester);
        handle.dispose();
      });
    }
  }

  testWidgets('the welcome, create, join and first profile screens meet the Android accessibility guidelines', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(BatchApp(client: fakeServer([]), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await accessible(tester);
    await tester.tap(find.text('Créer notre foyer'));
    await tester.pumpAndSettle();
    await accessible(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rejoindre un foyer'));
    await tester.pumpAndSettle();
    await accessible(tester);
    await tester.enterText(find.byType(TextField), 'ABCDEFGH');
    await tester.tap(find.text('Entrer'));
    await tester.pumpAndSettle();
    expect(find.text('Quelle assiette est la tienne\u00a0?'), findsOneWidget);
    await accessible(tester);
    await tester.tap(find.text('Emma'));
    await tester.pumpAndSettle();
    expect(find.text('Bienvenue Emma !'), findsOneWidget);
    await accessible(tester);
    handle.dispose();
  });

  for (var etape = 1; etape <= 8; etape++) {
    testWidgets('step $etape of the questionnaire meets the Android accessibility guidelines', (tester) async {
      FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
      SharedPreferences.setMockInitialValues({'questionnaire-etape': etape - 1});
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(BatchApp(client: fakeServer([], moi: nouveauFoyer([alex(), emma()])), today: DateTime(2026, 9, 26)));
      await tester.pumpAndSettle();
      expect(find.text('$etape sur 8'), findsOneWidget);
      await accessible(tester);
      handle.dispose();
    });
  }

  testWidgets('a profile meets the Android accessibility guidelines', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(BatchApp(client: fakeServer([]), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('personne-emma')));
    await tester.pumpAndSettle();
    await accessible(tester);
    handle.dispose();
  });
}
