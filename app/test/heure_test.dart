// L'heure du téléphone se lit sur chaque onglet, aussi en revenant de Découvrir, dont la barre du haut est transparente.
import 'package:batch_cooking/core/barre.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/catalogue.dart';
import 'fixtures/goldens.dart';
import 'fixtures/semaines.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  for (final sombre in [false, true]) {
    testWidgets('the clock stays readable on Découvrir and on every tab after it, ${sombre ? 'dark' : 'light'}', (tester) async {
      ecran(tester, const Size(360, 740), sombre: sombre);
      tester.view.padding = const FakeViewPadding(top: 96);
      final client = serveurCatalogue([], [], recettes: [{...recette}], decouvrir: () => [duCatalogue('c1', 'Curry')], semaine: semaineChoisie([recette]));
      await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 26)));
      await tester.pumpAndSettle();
      void lisible(String ou) => expect(SystemChrome.latestStyle?.statusBarIconBrightness, sombre ? Brightness.light : Brightness.dark, reason: ou);
      await tester.tap(find.byKey(const ValueKey('onglet-recettes')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Découvrir des recettes'));
      await tester.pumpAndSettle();
      lisible('Découvrir');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      for (final o in Onglet.values.reversed) {
        await tester.tap(find.byKey(ValueKey('onglet-${o.name}')));
        await tester.pumpAndSettle();
        lisible(o.name);
      }
    });
  }
}
