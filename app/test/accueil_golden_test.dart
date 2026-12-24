// L'accueil sans foyer : ses cocottes, clair, sombre, petit écran, texte à 200 % et en anglais.
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/goldens.dart';
import 'fixtures/serveur.dart';

void main() {
  preparerGoldens('accueil_golden_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  for (final (nom, taille, sombre, texte, langue) in [
    ('accueil', const Size(360, 800), false, 1.0, 'fr'),
    ('accueil-sombre', const Size(360, 800), true, 1.0, 'fr'),
    ('accueil-petit', const Size(360, 640), false, 1.0, 'fr'),
    ('accueil-200', const Size(360, 800), false, 2.0, 'fr'),
    ('accueil-en', const Size(360, 640), false, 1.0, 'en'),
  ]) {
    testWidgets('golden: the welcome screen, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(BatchApp(client: fakeServer([]), today: DateTime(2026, 9, 26)));
      await tester.pumpAndSettle();
      await chargerImages(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nom.png'));
      await accessible(tester);
      // les deux entrées restent à l'écran, et la suite se lit en faisant défiler
      expect(tester.getRect(find.bySemanticsIdentifier('accueil-rejoindre')).bottom, lessThanOrEqualTo(taille.height));
      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      final suite = find.textContaining(langue == 'fr' ? 'liste de courses' : 'shopping list');
      expect(tester.getRect(suite).bottom, lessThanOrEqualTo(tester.getRect(find.byType(ListView)).bottom));
      expect(tester.takeException(), isNull);
      handle.dispose();
    });
  }
}
