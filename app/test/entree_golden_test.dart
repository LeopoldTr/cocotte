// L'entrée : créer ou rejoindre un foyer, les huit questions, la bienvenue ; clair, sombre, petit écran, 200 %, anglais.
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/entree.dart';
import 'fixtures/goldens.dart';
import 'fixtures/serveur.dart';

void main() {
  preparerGoldens('entree_golden_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => Intl.defaultLocale = null);

  Future<void> capturer(WidgetTester tester, String nom) async {
    await chargerImages(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nom.png'));
    await accessible(tester);
    expect(tester.takeException(), isNull);
  }

  const grand = Size(360, 800), petit = Size(360, 640);

  Future<void> toucher(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('creating a household asks for a first name on a plain page', (tester) async {
    ecran(tester, grand);
    await tester.pumpWidget(BatchApp(client: fakeServer([]), today: samedi));
    await tester.pumpAndSettle();
    await toucher(tester, find.text('Créer notre foyer'));
    await tester.enterText(find.byType(TextField), 'Camille');
    await tester.pumpAndSettle();
    await capturer(tester, 'entree-prenom');
  });

  for (final (nom, taille, sombre, texte, langue, rejoindre, entrer) in [
    ('entree-code', grand, false, 1.0, 'fr', 'Rejoindre un foyer', 'Entrer'),
    ('entree-code-200', petit, false, 2.0, 'fr', 'Rejoindre un foyer', 'Entrer'),
    ('entree-code-en', grand, true, 1.0, 'en', 'Join a household', 'Enter'),
  ]) {
    testWidgets('a wrong code is said right under it: $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
      await tester.pumpWidget(BatchApp(client: fakeServer([]), today: samedi));
      await tester.pumpAndSettle();
      await toucher(tester, find.text(rejoindre));
      await tester.enterText(find.byType(TextField), 'RY58ZRQK');
      await toucher(tester, find.text(entrer));
      await capturer(tester, nom);
    });
  }

  for (final (nom, taille, sombre, texte) in [
    ('entree-qui', grand, false, 1.0),
    ('entree-qui-sombre', grand, true, 1.0),
    ('entree-qui-200', petit, false, 2.0),
  ]) {
    testWidgets('each person has a plate to recognise: $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte);
      await tester.pumpWidget(BatchApp(client: fakeServer([]), today: samedi));
      await tester.pumpAndSettle();
      await toucher(tester, find.text('Rejoindre un foyer'));
      await tester.enterText(find.byType(TextField), 'ABCDEFGH');
      await toucher(tester, find.text('Entrer'));
      await capturer(tester, nom);
    });
  }

  testWidgets('whoever joins says what they eat on their own page', (tester) async {
    ecran(tester, const Size(360, 1500));
    await tester.pumpWidget(BatchApp(client: fakeServer([]), today: samedi));
    await tester.pumpAndSettle();
    await toucher(tester, find.text('Rejoindre un foyer'));
    await tester.enterText(find.byType(TextField), 'ABCDEFGH');
    await toucher(tester, find.text('Entrer'));
    await toucher(tester, find.text('Emma'));
    await capturer(tester, 'entree-bienvenue');
  });

  Future<void> question(WidgetTester tester, int n, String langue) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({'questionnaire-etape': n - 1, 'langue': langue});
    await tester.pumpWidget(BatchApp(client: serveurEntree(), today: samedi));
    await tester.pumpAndSettle();
  }

  for (var n = 1; n <= 8; n++) {
    for (final (suffixe, taille, sombre, texte, langue) in [
      ('', grand, false, 1.0, 'fr'),
      ('-sombre', grand, true, 1.0, 'fr'),
      ('-200', petit, false, 2.0, 'fr'),
      if (n.isEven) ('-petit', petit, false, 1.0, 'fr'),
      if (n.isOdd) ('-en', grand, false, 1.0, 'en'),
    ]) {
      testWidgets('question $n$suffixe', (tester) async {
        ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
        await question(tester, n, langue);
        await capturer(tester, 'question-$n$suffixe');
      });
    }
  }
}
