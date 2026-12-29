import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  testWidgets('the session day and the days off come before the meal grid, which then leaves the days off out', (tester) async {
    final corps = await ouvrirEtape(tester, 2);
    expect(find.text('3 sur 8'), findsOneWidget);
    expect(find.text('Quel jour on cuisine\u00a0?'), findsOneWidget);
    await toucher(tester, find.byKey(const ValueKey('choix-jour-session-samedi')));
    expect(corps.last, reglage({'jour_session': 6}));
    expect(find.text('Les repas vont du dimanche au samedi suivant.'), findsOneWidget);
    await toucher(tester, find.byKey(const ValueKey('jour-off-dimanche')));
    expect(corps.last, reglage({'jours_off': [7]}));
    await toucher(tester, find.byKey(const ValueKey('jour-off-lundi')));
    expect(corps.last, reglage({'jours_off': [1, 7]}));

    await toucher(tester, find.text('Suivant'));
    expect(find.text('Alex, tu manges où\u00a0?'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getInt(await cleAffichee('questionnaire-etape')), 3);
    expect(find.text('Sans Cocotte\u00a0: lundi et dimanche'), findsOneWidget);
    expect(find.text('Samedi, rien de prévu'), findsOneWidget);
    // 8 repas pour un adulte, 8 demi-portions pour un enfant
    expect(find.text('12 portions par semaine, à\u00a02'), findsOneWidget);
    // du mardi au vendredi, midi et soir ; le lundi sans Cocotte n'a rien à toucher
    expect(find.text('maison'), findsNWidgets(8));
    expect(find.byKey(const ValueKey('repas-lundi-midi')), findsNothing);
    // le week-end se déplie pour qui veut y prévoir un repas
    await toucher(tester, find.byTooltip('Prévoir aussi des repas le week-end'));
    await toucher(tester, find.byKey(const ValueKey('repas-samedi-soir')));
    final repas = ((corps.last['PUT /membres/m1'] as Map)['profil'] as Map)['repas'] as List;
    // ceux du lundi restent dans sa semaine
    expect([repas[0], repas[1], repas[10], repas[11]], ['maison', 'maison', null, 'maison']);
  });

  testWidgets('the shopping step saves the day, lets it be unsaid, and saves the place', (tester) async {
    final corps = await ouvrirEtape(tester, 4);
    expect(find.text('5 sur 8'), findsOneWidget);
    expect(find.text('Et les courses\u00a0?'), findsOneWidget);
    await toucher(tester, find.byKey(const ValueKey('choix-jour-courses-samedi')));
    expect(corps.last, reglage({'jour_courses': 6}));
    await toucher(tester, find.byKey(const ValueKey('choix-jour-courses-samedi')));
    expect(corps.last, reglage({'jour_courses': null}));
    for (final lieu in ['Marché', 'Supermarché', 'Drive', 'Un peu de tout']) {
      expect(find.text(lieu), findsOneWidget);
    }
    await toucher(tester, find.text('Marché'));
    expect(corps.last, reglage({'lieu_courses': 'marche'}));
    expect(tester.getSemantics(find.bySemanticsLabel('Marché')), isSemantics(isSelected: true, isButton: true));
    await toucher(tester, find.text('Drive'));
    expect(corps.last, reglage({'lieu_courses': 'drive'}));
    await toucher(tester, find.text('Suivant'));
    expect(find.text('Qu\'est-ce que\u00a0tu\u00a0as en\u00a0cuisine\u00a0?'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getInt(await cleAffichee('questionnaire-etape')), 5);
  });

  testWidgets('the equipment step is a set of shelves, each tap putting an appliance on the counter or back', (tester) async {
    final corps = await ouvrirEtape(tester, 5);
    expect(find.text('6 sur 8'), findsOneWidget);
    expect(find.bySemanticsLabel('Robot cuiseur, Thermomix, Monsieur Cuisine…'), findsOneWidget);
    expect(find.text('Rien encore\u00a0: touche ce que tu as.'), findsOneWidget);
    await toucher(tester, find.text('Four'));
    expect(corps.last, reglage({'equipement': ['four']}));
    // posé sur le plan de travail, au-dessus des autres
    expect(tester.getTopLeft(find.text('Four')).dy, lessThan(tester.getTopLeft(find.text('Touche ce que tu as aussi')).dy));
    await toucher(tester, find.text('Airfryer'));
    expect(corps.last, reglage({'equipement': ['four', 'airfryer']}));
    await toucher(tester, find.text('Four'));
    expect(corps.last, reglage({'equipement': ['airfryer']}));
    await toucher(tester, find.text('Suivant'));
    expect(find.text('Un dimanche à\u00a0ta\u00a0mesure'), findsOneWidget);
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
    await toucher(tester, find.byKey(const ValueKey('foyer-organisation')));
    // l'équipement du foyer est déjà coché
    for (final nom in ['Four', 'Robot cuiseur']) {
      expect(tester.getTopLeft(find.text(nom)).dy, lessThan(tester.getTopLeft(find.text('Touche ce que tu as aussi')).dy));
    }
    await toucher(tester, find.byKey(const ValueKey('jour-off-dimanche')));
    expect(corps.last, reglage({'jours_off': [7]}));
    await toucher(tester, find.byKey(const ValueKey('choix-jour-courses-samedi')));
    await toucher(tester, find.text('Marché'));
    expect(corps.last, reglage({'lieu_courses': 'marche'}));
    await toucher(tester, find.byKey(const ValueKey('choix-pays')));
    await toucher(tester, find.byKey(const ValueKey('pays-BE')));
    expect(corps.last, reglage({'pays': 'BE'}));
    await tester.ensureVisible(find.text('Robot cuiseur'));
    await tester.pumpAndSettle();
    await toucher(tester, find.text('Robot cuiseur'));
    expect(corps.last, reglage({'equipement': ['four']}));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^4.h de cuisine au plus, deux personnes aux fourneaux\. Courses samedi, au marché\. Rien de prévu dimanche\.')), findsOneWidget);
  });
}
