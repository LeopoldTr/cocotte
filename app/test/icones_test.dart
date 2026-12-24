// L'icône de l'app, du web et de la boutique : la cocotte de l'app, couvercle posé. Regénérer : flutter test --update-goldens test/icones_test.dart
@Tags(['shots'])
library;

import 'package:batch_cooking/core/cocotte.dart';
import 'package:batch_cooking/core/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _android = '../android/app/src/main/res/mipmap-';
const _ios = '../ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-';
// le fond de ic_launcher_background.xml
const _fond = Color(0xFFC6DE5B);

void main() {
  // part : la largeur de la cocotte dans l'icône ; chaque masque d'Android ou du web garde ses anses entières
  void icone(String fichier, double cote, {double part = .9, Color? fond = _fond}) => testWidgets(fichier, (tester) async {
    tester.view.physicalSize = const Size.square(1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const cle = Key('icone');
    await tester.pumpWidget(
      Center(
        child: RepaintBoundary(
          key: cle,
          child: Container(width: cote, height: cote, color: fond, alignment: Alignment.center, child: Cocotte.fermee(email: Email.framboise, largeur: cote * part)),
        ),
      ),
    );
    await expectLater(find.byKey(cle), matchesGoldenFile(fichier));
  });

  for (final (densite, k) in [('mdpi', 1.0), ('hdpi', 1.5), ('xhdpi', 2.0), ('xxhdpi', 3.0), ('xxxhdpi', 4.0)]) {
    icone('$_android$densite/ic_launcher.png', 48 * k);
    icone('$_android$densite/ic_launcher_foreground.png', 108 * k, part: .6, fond: null);
  }
  for (final cote in [192, 512]) {
    icone('../web/icons/Icon-$cote.png', cote.toDouble());
    icone('../web/icons/Icon-maskable-$cote.png', cote.toDouble(), part: .78);
  }
  icone('../web/favicon.png', 32, part: 1);
  for (final (points, echelles) in [('20', [1, 2, 3]), ('29', [1, 2, 3]), ('40', [1, 2, 3]), ('60', [2, 3]), ('76', [1, 2]), ('83.5', [2]), ('1024', [1])]) {
    for (final e in echelles) {
      icone('$_ios${points}x$points@${e}x.png', double.parse(points) * e);
    }
  }
}
