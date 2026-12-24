// La cuisine : une cocotte par recette en haut, la dose dans la grande, et ses états ; clair, sombre, petit écran, 200 %, anglais.
import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/cuisine/cuisine_page.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/cuisine.dart';
import 'fixtures/goldens.dart';
import 'fixtures/serveur.dart';

void main() {
  preparerGoldens('cuisine_golden_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => Intl.defaultLocale = null);

  // [recette] : le rang de sa cocotte dans la rangée ; l'horloge avance à la main, les comptes à rebours ne s'arrêtent jamais
  Future<void> ouvrir(WidgetTester tester, MockClient client, {int? recette}) async {
    await tester.pumpWidget(BatchApp(client: client, today: dimanche));
    await tester.pumpAndSettle();
    ouvrirCuisine(tester.element(find.byType(NavigationBar)));
    await tester.pumpAndSettle();
    if (recette == null) return;
    await tester.tap(find.byKey(ValueKey('cuisine-recette-$recette')));
    await tester.pumpAndSettle();
  }

  Future<void> capturer(WidgetTester tester, String nom, {bool contraste = true}) async {
    await chargerImages(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nom.png'));
    // le texte qui s'efface au bord d'une longue étape fausse le contraste mesuré : l'écran entier le porte sur les autres captures
    if (contraste) {
      await accessible(tester);
    } else {
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  }

  const grand = Size(360, 800), petit = Size(360, 640);
  for (final (nom, recette, taille, sombre, texte, langue) in [
    ('cuisine', 3, grand, false, 1.0, 'fr'),
    ('cuisine-sombre', 3, grand, true, 1.0, 'fr'),
    ('cuisine-petit', 3, petit, false, 1.0, 'fr'),
    ('cuisine-200', 3, grand, false, 2.0, 'fr'),
    ('cuisine-en', 3, grand, false, 1.0, 'en'),
    ('cuisine-six-doses', 4, grand, false, 1.0, 'fr'),
    ('cuisine-six-doses-sombre', 4, petit, true, 1.0, 'fr'),
    ('cuisine-au-feu', 2, grand, false, 1.0, 'fr'),
    ('cuisine-finie', 1, petit, false, 1.0, 'fr'),
    ('cuisine-sans-dose', 5, petit, false, 1.0, 'fr'),
  ]) {
    testWidgets('golden: cooking, $nom', (tester) async {
      ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
      await ouvrir(tester, serveurCuisine(), recette: recette);
      await capturer(tester, nom, contraste: nom != 'cuisine-petit');
    });
  }

  testWidgets('golden: a step already done, with its cooking time in the next one', (tester) async {
    ecran(tester, petit);
    await ouvrir(tester, serveurCuisine(), recette: 5);
    await tester.tap(find.byKey(const ValueKey('etape-point-1')));
    await tester.pumpAndSettle();
    await capturer(tester, 'cuisine-faite');
  });

  testWidgets('golden: the cooking time in the pot before the timer starts', (tester) async {
    ecran(tester, petit);
    await ouvrir(tester, serveurCuisine(), recette: 4);
    await tester.tap(find.byTooltip('Étape suivante'));
    await tester.pumpAndSettle();
    await capturer(tester, 'cuisine-minutes');
  });

  testWidgets('golden: what to take out, the memo and what to leave to the others', (tester) async {
    ecran(tester, grand);
    await ouvrir(tester, serveurCuisine(), recette: 3);
    await tester.tap(find.bySemanticsIdentifier('cuisine-ingredients'));
    await tester.pumpAndSettle();
    await capturer(tester, 'cuisine-ingredients');
  });

  List<Json> minuteurs() => [
    minuteur('m1', 'chili', 2, const Duration(minutes: 12, seconds: 40)),
    minuteur('m2', 'porc', 7, const Duration(minutes: 31, seconds: 10)),
    minuteur('m3', 'dahl', 4, const Duration(seconds: -5)),
  ];

  testWidgets('golden: a timer that rang, in the kitchen', (tester) async {
    ecran(tester, grand);
    await ouvrir(tester, serveurCuisine(minuteurs: minuteurs()), recette: 3);
    await capturer(tester, 'cuisine-sonne');
  });

  testWidgets('golden: the timers follow outside the kitchen', (tester) async {
    ecran(tester, petit);
    await tester.pumpWidget(BatchApp(client: serveurCuisine(minuteurs: minuteurs()), today: dimanche));
    await tester.pumpAndSettle();
    await capturer(tester, 'minuteurs-hors-cuisine');
  });

  for (final (nom, sombre, texte) in [('cuisine-session-finie', false, 1.0), ('cuisine-session-finie-200', true, 2.0)]) {
    testWidgets('golden: the session is over, $nom', (tester) async {
      ecran(tester, grand, sombre: sombre, texte: texte);
      await ouvrir(tester, serveurCuisine(finie: true));
      await capturer(tester, nom);
    });
  }

  testWidgets('golden: nothing to cook', (tester) async {
    ecran(tester, petit);
    await ouvrir(tester, serveurCuisine(etapes: []));
    await capturer(tester, 'cuisine-vide');
  });
}
