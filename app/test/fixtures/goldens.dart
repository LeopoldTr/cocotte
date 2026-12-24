import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Un golden se compare à 0,5 % près : les bords des lettres diffèrent un peu entre macOS et la CI Linux.
class _Tolerant extends LocalFileComparator {
  _Tolerant(super.testFile);

  static const _ecartMax = .005;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final r = await GoldenFileComparator.compareLists(imageBytes, await getGoldenBytes(golden));
    if (r.passed || r.diffPercent <= _ecartMax) return true;
    throw FlutterError(await generateFailureOutput(r, golden, basedir));
  }
}

// à appeler en tête de main() : les vraies polices, et la tolérance ; fichier : le nom du test dans test/
void preparerGoldens(String fichier) {
  final avant = goldenFileComparator;
  setUpAll(() async {
    goldenFileComparator = _Tolerant(Uri.file('${Directory.current.path}/test/$fichier'));
    for (final (famille, chemin) in [
      ('BagelFatOne', 'assets/fonts/BagelFatOne-Regular.ttf'),
      ('Figtree', 'assets/fonts/Figtree.ttf'),
      ('packages/lucide_icons_flutter/Lucide', 'packages/lucide_icons_flutter/assets/lucide.ttf'),
    ]) {
      await (FontLoader(famille)..addFont(rootBundle.load(chemin))).load();
    }
  });
  tearDownAll(() => goldenFileComparator = avant);
}

// les images de l'app se décodent hors de l'horloge du test
Future<void> chargerImages(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate().toList()) {
      final image = (e.widget as Image).image;
      if (image is! NetworkImage) await precacheImage(image, e, onError: (_, _) {});
    }
  });
  await tester.pumpAndSettle();
}

// un téléphone de cette taille, ce thème, ce grossissement et cette langue, le temps du test
void ecran(WidgetTester tester, Size taille, {bool sombre = false, double texte = 1, String langue = 'fr'}) {
  tester.view.physicalSize = taille * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  tester.platformDispatcher
    ..textScaleFactorTestValue = texte
    ..platformBrightnessTestValue = sombre ? Brightness.dark : Brightness.light
    ..localesTestValue = [Locale(langue)];
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}
