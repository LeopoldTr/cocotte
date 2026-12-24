import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Un golden se compare par blocs de 8 × 8 pixels : macOS et la CI Linux ne lissent pas pareil le bord des lettres,
// et seule la moyenne d'un bloc dit si quelque chose a vraiment changé.
class _ParBlocs extends LocalFileComparator {
  _ParBlocs(super.testFile);

  static const _cote = 8;
  // écart de moyenne (sur 255) à partir duquel un bloc a changé, et part de blocs changés tolérée
  static const _ecartMax = 40, _partMax = .006;

  static Future<(int, int, ByteData)> _pixels(Uint8List png) async {
    final codec = await ui.instantiateImageCodec(png);
    final image = (await codec.getNextFrame()).image;
    final octets = (await image.toByteData())!;
    final r = (image.width, image.height, octets);
    image.dispose();
    codec.dispose();
    return r;
  }

  static double partChangee(ByteData a, ByteData b, int l, int h) {
    var changes = 0, total = 0;
    for (var y = 0; y + _cote <= h; y += _cote) {
      for (var x = 0; x + _cote <= l; x += _cote) {
        total++;
        final ecarts = [0, 0, 0];
        for (var i = 0; i < _cote * _cote; i++) {
          final o = ((y + i ~/ _cote) * l + x + i % _cote) * 4;
          for (var c = 0; c < 3; c++) {
            ecarts[c] += a.getUint8(o + c) - b.getUint8(o + c);
          }
        }
        if (ecarts.any((e) => e.abs() > _ecartMax * _cote * _cote)) changes++;
      }
    }
    return changes / total;
  }

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final attendu = Uint8List.fromList(await getGoldenBytes(golden));
    final (la, ha, a) = await _pixels(imageBytes);
    final (lb, hb, b) = await _pixels(attendu);
    if (la == lb && ha == hb) {
      final part = partChangee(a, b, la, ha);
      if (part <= _partMax) return true;
      debugPrint('$golden : ${(part * 100).toStringAsFixed(2)} % des blocs ont changé');
    }
    throw FlutterError(await generateFailureOutput(await GoldenFileComparator.compareLists(imageBytes, attendu), golden, basedir));
  }
}

// à appeler en tête de main() : les vraies polices, et la tolérance ; fichier : le nom du test dans test/
void preparerGoldens(String fichier) {
  final avant = goldenFileComparator;
  setUpAll(() async {
    goldenFileComparator = _ParBlocs(Uri.file('${Directory.current.path}/test/$fichier'));
    for (final (famille, chemin) in [
      ('BagelFatOne', 'assets/fonts/BagelFatOne-Regular.ttf'),
      ('Figtree', 'assets/fonts/Figtree.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
      ('packages/lucide_icons_flutter/Lucide', 'packages/lucide_icons_flutter/assets/lucide.ttf'),
      ('packages/lucide_icons_flutter/Lucide600', 'packages/lucide_icons_flutter/assets/build_font/LucideVariable-w600.ttf'),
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
  // un MaterialApp nu suit le téléphone, l'app entière la langue choisie dessus
  if (langue != 'fr') SharedPreferences.setMockInitialValues({'langue': langue});
}
