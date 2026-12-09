import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'fixtures/espaces.dart';
import 'fixtures/foyer.dart';
import 'fixtures/serveur.dart';

// un foyer qui commence l'accueil guidé, sans équipement dit
Map<String, dynamic> foyerNeuf() {
  final moi = nouveauFoyer([alex(), emma()]);
  moi['foyer']['reglages']['equipement'] = <String>[];
  return moi;
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
  });

  Future<List<Map<String, Object?>>> ouvrirEtape(WidgetTester tester, int etape) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'questionnaire-etape': etape});
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer([], corps: corps, moi: foyerNeuf()), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    return corps;
  }

  Future<void> toucher(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Map<String, Object?> reglage(Map<String, Object?> v) => {'PUT /foyer/reglages': v};

  testWidgets('the session day and the days off come before the meal grid, which then shows the days off greyed and locked', (tester) async {
    final corps = await ouvrirEtape(tester, 2);
    expect(find.text('Étape 3/8'), findsOneWidget);
    expect(find.text('Quel jour cuisines-tu ?'), findsOneWidget);
    await toucher(tester, find.byKey(const ValueKey('choix-jour-session-samedi')));
    expect(corps.last, reglage({'jour_session': 6}));
    expect(find.text('Les repas préparés vont du dimanche au samedi suivant.'), findsOneWidget);
    await toucher(tester, find.byKey(const ValueKey('jour-off-dimanche')));
    expect(corps.last, reglage({'jours_off': [7]}));
    await toucher(tester, find.byKey(const ValueKey('jour-off-lundi')));
    expect(corps.last, reglage({'jours_off': [1, 7]}));

    await toucher(tester, find.text('Suivant'));
    expect(find.text('Quels repas préparer à l\'avance ?'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getInt(await cleAffichee('questionnaire-etape')), 3);
    // lundi et dimanche, midi et soir, pour deux personnes
    expect(find.text('jour off'), findsNWidgets(8));
    // 8 repas pour un adulte, 8 demi-portions pour un enfant
    expect(find.text('12 portions par semaine'), findsOneWidget);
    final avant = corps.length;
    await toucher(tester, find.text('jour off').first);
    expect(corps.length, avant);
    // la grille de chacun garde ses repas du lundi
    expect(find.text('Maison'), findsNWidgets(16));
  });

  testWidgets('the shopping step saves the day, lets it be unsaid, and saves the place', (tester) async {
    final corps = await ouvrirEtape(tester, 4);
    expect(find.text('Étape 5/8'), findsOneWidget);
    expect(find.text('Tes courses'), findsOneWidget);
    await toucher(tester, find.byKey(const ValueKey('choix-jour-courses-samedi')));
    expect(corps.last, reglage({'jour_courses': 6}));
    await toucher(tester, find.byKey(const ValueKey('choix-jour-courses-samedi')));
    expect(corps.last, reglage({'jour_courses': null}));
    for (final lieu in ['Marché', 'Supermarché', 'Drive', 'Un peu de tout']) {
      expect(find.text(lieu), findsOneWidget);
    }
    await toucher(tester, find.text('Marché'));
    expect(corps.last, reglage({'lieu_courses': 'marche'}));
    expect(find.byIcon(LucideIcons.circleCheck), findsOneWidget);
    await toucher(tester, find.text('Drive'));
    expect(corps.last, reglage({'lieu_courses': 'drive'}));
    await toucher(tester, find.text('Suivant'));
    expect(find.text('Ton équipement'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getInt(await cleAffichee('questionnaire-etape')), 5);
  });

  testWidgets('the equipment step is a grid of illustrated tiles, each tap adding or removing one appliance', (tester) async {
    final corps = await ouvrirEtape(tester, 5);
    expect(find.text('Étape 6/8'), findsOneWidget);
    expect(find.bySemanticsLabel('Robot cuiseur, Thermomix, Monsieur Cuisine…'), findsOneWidget);
    await toucher(tester, find.text('Four'));
    expect(corps.last, reglage({'equipement': ['four']}));
    await toucher(tester, find.text('Airfryer'));
    expect(corps.last, reglage({'equipement': ['four', 'airfryer']}));
    expect(find.byIcon(LucideIcons.circleCheck), findsNWidgets(2));
    await toucher(tester, find.text('Four'));
    expect(corps.last, reglage({'equipement': ['airfryer']}));
    await toucher(tester, find.text('Suivant'));
    expect(find.text('Ton organisation'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getInt(await cleAffichee('questionnaire-etape')), 6);
  });

  testWidgets('Foyer → Organisation edits the same settings and its summary line follows', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer([], corps: corps), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await toucher(tester, find.text('Foyer').last);
    await toucher(tester, find.text('Organisation'));
    // l'équipement du foyer est déjà coché
    expect(find.byIcon(LucideIcons.circleCheck), findsNWidgets(2));
    await toucher(tester, find.byKey(const ValueKey('jour-off-dimanche')));
    expect(corps.last, reglage({'jours_off': [7]}));
    await toucher(tester, find.byKey(const ValueKey('choix-jour-courses-samedi')));
    await toucher(tester, find.text('Marché'));
    expect(corps.last, reglage({'lieu_courses': 'marche'}));
    await toucher(tester, find.byKey(const ValueKey('choix-pays')));
    await toucher(tester, find.byKey(const ValueKey('pays-BE')));
    expect(corps.last, reglage({'pays': 'BE'}));
    await toucher(tester, find.text('Robot cuiseur'));
    expect(corps.last, reglage({'equipement': ['four']}));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^Dimanche\W+240\Wmin max\W+à\W2\W+sans plan dim\.\W+courses sam\. au marché$')), findsOneWidget);
  });
}
