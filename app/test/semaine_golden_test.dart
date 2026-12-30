// La semaine validée en bandes : clair, sombre, petit écran, 200 %, anglais, puis ses états sans plan.
import 'dart:async';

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
  preparerGoldens('semaine_golden_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  // mardi soir, lundi est mangé
  final mardi = DateTime(2026, 9, 29, 18, 40);

  for (final (nom, taille, sombre, texte, langue, quand) in [
    ('semaine', const Size(360, 800), false, 1.0, 'fr', mardi),
    ('semaine-sombre', const Size(360, 800), true, 1.0, 'fr', mardi),
    ('semaine-petit', const Size(360, 640), false, 1.0, 'fr', mardi),
    ('semaine-200', const Size(360, 2000), false, 2.0, 'fr', mardi),
    ('semaine-130', const Size(360, 800), false, 1.3, 'fr', mardi),
    ('semaine-en', const Size(360, 800), false, 1.0, 'en', mardi),
    ('semaine-alertes', const Size(360, 800), false, 1.0, 'fr', DateTime(2026, 9, 29, 11)),
    ('semaine-jeudi', const Size(360, 1100), false, 1.0, 'fr', DateTime(2026, 10, 1, 12)),
    ('semaine-vendredi', const Size(360, 1000), false, 1.0, 'fr', DateTime(2026, 10, 2, 18)),
  ]) {
    testWidgets('golden: the validated week, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(BatchApp(client: serveurPlan(nom == 'semaine-alertes' ? {...semainePleine(), 'depense_reelle': null, 'foyer_change': true, 'rapport': {...semainePleine()['rapport']! as Map, 'errors': [{'code': 'allergene', 'texte': 'arachides : «\u00a0cacahuètes\u00a0» à l\'étape 2 (Tajine de poulet aux olives), Emma'}]}} : null), today: quand));
      await tester.pumpAndSettle();
      await chargerImages(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nom.png'));
      await accessible(tester);
      expect(tester.takeException(), isNull);
      handle.dispose();
    });
  }

  testWidgets('golden: one day, its dishes with who eats them', (tester) async {
    ecran(tester, const Size(360, 640));
    await tester.pumpWidget(BatchApp(client: serveurPlan(), today: mardi));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.bySemanticsIdentifier('jour-vendredi'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.bySemanticsIdentifier('jour-vendredi'));
    await tester.pumpAndSettle();
    await chargerImages(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/semaine-jour.png'));
    await accessible(tester);
  });

  testWidgets('golden: a past week, its dishes and our opinions', (tester) async {
    ecran(tester, const Size(360, 640));
    await tester.pumpWidget(BatchApp(client: serveurPlan(), today: DateTime(2026, 10, 2, 18)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Semaine précédente'));
    await tester.pumpAndSettle();
    await chargerImages(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/semaine-passee.png'));
    await accessible(tester);
  });

  testWidgets('golden: the week while it loads, then the error with a way to retry', (tester) async {
    ecran(tester, const Size(360, 640));
    final attente = Completer<http.Response>();
    await tester.pumpWidget(BatchApp(client: MockClient((_) => attente.future), today: mardi));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.bySemanticsLabel('On charge ta semaine'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/semaine-attente.png'));
    attente.completeError(http.ClientException('hors ligne'));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/semaine-erreur.png'));
  });
}
