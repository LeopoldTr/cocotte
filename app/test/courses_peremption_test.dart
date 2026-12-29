import 'dart:convert';

import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/courses/conservation.dart';
import 'package:batch_cooking/courses/rayon.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/courses.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

// courses le dimanche 20 septembre, session le dimanche 27 : la tomate se garde, le poulet attend la veille de la session
Map<String, Object?> semaineAvecPeremption() => {
  ...semaineAvecCourses(),
  'date_courses': '2026-09-20',
  'rapport': {
    ...(semaineAvecCourses()['rapport'] as Json),
    'paid': 9.2,
    'courses': [
      {'nom': 'tomate', 'rayon': 'Fruits et légumes', 'besoin': '1 kg', 'achat': '1 kg', 'surplus': false, 'cout': 3.2, 'verifier': <String>[], 'garde_jours': 10, 'premiere_cuisson': '2026-09-27', 'derniere_cuisson': '2026-09-27', 'limite_peremption': '2026-09-27', 'se_garde': true, 'acheter_des': '2026-09-17', 'perissable': true},
      {'nom': 'riz basmati', 'rayon': 'Épicerie', 'besoin': '500 g', 'achat': '1 kg', 'surplus': true, 'cout': 2, 'verifier': <String>[], 'garde_jours': 180, 'premiere_cuisson': '2026-09-27', 'derniere_cuisson': '2026-09-27', 'limite_peremption': '2026-09-27', 'se_garde': true, 'acheter_des': '2026-03-31', 'perissable': false},
      {'nom': 'blanc de poulet', 'rayon': 'Boucherie', 'besoin': '600 g', 'achat': '600 g', 'surplus': false, 'cout': 4, 'verifier': <String>[], 'garde_jours': 1, 'premiere_cuisson': '2026-09-27', 'derniere_cuisson': '2026-09-27', 'limite_peremption': '2026-09-27', 'se_garde': false, 'acheter_des': '2026-09-26', 'perissable': true},
    ],
  },
};

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> ouvrirCourses(WidgetTester tester, Map<String, Object?> semaine, {List<Json>? puts, List<String>? partages}) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    final serveur = fakeServer([]);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async {
          if (r.method == 'PUT' && r.url.path.startsWith('/semaines/2026-W40/courses/')) {
            final body = jsonDecode(r.body) as Json;
            puts?.add(body);
            final p = body['peremption'] as String?;
            return json({'nom': r.url.pathSegments.last, 'coche': body['coche'], 'achat': body['achat'], 'acheter': false, 'par': 'Alex', 'peremption': p, 'peremption_courte': p != null && p.compareTo('2026-09-27') < 0});
          }
          return switch ('${r.method} ${r.url.path}') {
            'GET /recettes' => json([recette, satay]),
            'GET /semaines/2026-W40' => json(semaine),
            _ => await relayer(serveur, r),
          };
        }),
        partager: (texte) async => partages?.add(texte),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
  }

  testWidgets('what would not keep until it is cooked waits apart with its earliest date, and the shared text says so', (tester) async {
    final partages = <String>[];
    await ouvrirCourses(tester, semaineAvecPeremption(), partages: partages);

    expect(find.textContaining('Courses le'), findsOneWidget);
    final plusTard = find.ancestor(of: find.text('À acheter plus tard'), matching: find.byType(BandeRayon));
    expect(find.descendant(of: plusTard, matching: find.text('blanc de poulet')), findsOneWidget);
    expect(find.descendant(of: plusTard, matching: find.textContaining('Dès le')), findsOneWidget);
    expect(find.descendant(of: plusTard, matching: find.text('tomate')), findsNothing);
    expect(find.text('tomate'), findsOneWidget);
    await accessible(tester);

    await tester.tap(find.byTooltip('Partager la liste'));
    await tester.pumpAndSettle();
    expect(partages.single, startsWith('Fruits et légumes\n- tomate (1 kg)'));
    expect(partages.single, contains('\n\nÀ acheter plus tard\n- blanc de poulet (600 g), dès le '));
    expect(partages.single, isNot(contains('poulet (600 g)\n')));
  });

  // la ligne du poulet remplacée par champs : le reste de la semaine ne change pas
  Map<String, Object?> avecPoulet(Json champs) {
    final semaine = semaineAvecPeremption();
    final rapport = semaine['rapport'] as Json;
    final courses = [for (final c in List<Json>.from(rapport['courses'] as List)) c['nom'] == 'blanc de poulet' ? {...c, ...champs} : c];
    return {...semaine, 'rapport': {...rapport, 'courses': courses}};
  }

  testWidgets('an item cooked on days further apart than it keeps says to buy it in as many goes, with every date', (tester) async {
    final partages = <String>[];
    // le poulet cuisiné les 25, 27 et 29 septembre ne se garde qu'un jour : trois achats
    await ouvrirCourses(tester, avecPoulet({'acheter_des': '2026-09-24', 'achats': ['2026-09-24', '2026-09-26', '2026-09-28']}), partages: partages);
    final plusTard = find.ancestor(of: find.text('À acheter plus tard'), matching: find.byType(BandeRayon));
    final dates = ['2026-09-24', '2026-09-26', '2026-09-28'].map(dateCourte).toList();
    final attendu = 'À acheter en 3 fois : dès le ${dates[0]}, puis dès le ${dates[1]}, puis dès le ${dates[2]}';
    expect(find.descendant(of: plusTard, matching: find.text(attendu)), findsOneWidget);
    await tester.tap(find.byTooltip('Partager la liste'));
    await tester.pumpAndSettle();
    expect(partages.single, contains('- blanc de poulet (600 g), à acheter en 3 fois : dès le '));
  });

  testWidgets('an item already cooked before the shopping date waits in its own band, with that cooking day', (tester) async {
    final partages = <String>[];
    await ouvrirCourses(tester, avecPoulet({'cuisson_avant_courses': '2026-09-18', 'achats': ['2026-09-26']}), partages: partages);
    final avant = find.ancestor(of: find.text('Cuisiné avant ces courses'), matching: find.byType(BandeRayon));
    expect(find.descendant(of: avant, matching: find.text('blanc de poulet')), findsOneWidget);
    expect(find.descendant(of: avant, matching: find.text('Cuisiné le ${dateCourte('2026-09-18')} : avant ces courses')), findsOneWidget);
    expect(find.text('À acheter plus tard'), findsNothing);
    await tester.tap(find.byTooltip('Partager la liste'));
    await tester.pumpAndSettle();
    expect(partages.single, contains('\n\nCuisiné avant ces courses\n- blanc de poulet (600 g), cuisiné le '));
  });

  testWidgets('ticking a perishable item offers to note its use-by date, and a date before its last meal raises an alert', (tester) async {
    final puts = <Json>[];
    await ouvrirCourses(tester, semaineAvecPeremption(), puts: puts);

    await tester.tap(find.text('tomate'));
    await tester.pumpAndSettle();
    expect(find.text('tomate dans le panier : noter sa date de péremption\u00a0?'), findsOneWidget);
    await tester.tap(find.widgetWithText(SnackBarAction, 'Noter'));
    await tester.pumpAndSettle();
    expect(find.text("Date lue sur l'emballage"), findsOneWidget);
    await tester.tap(find.text('26'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(puts.last, {'coche': true, 'achat': '1 kg', 'peremption': '2026-09-26'});
    expect(find.textContaining('Périme le'), findsWidgets);
    // la date notée se relit sous la ligne
    await ouvrirPris(tester, 'Fruits et légumes');
    expect(find.textContaining('À consommer avant le'), findsOneWidget);
  });

  testWidgets('a non-perishable item ticks without asking for a date', (tester) async {
    await ouvrirCourses(tester, semaineAvecPeremption());
    await tester.tap(find.text('riz basmati'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Noter la date de péremption'), findsNothing);
  });

  testWidgets('an old week without a shopping date or shelf lives still shows its list, with nothing put aside', (tester) async {
    await ouvrirCourses(tester, semaineAvecCourses());
    expect(find.text('tomate'), findsOneWidget);
    expect(find.text('tahini'), findsOneWidget);
    expect(find.textContaining('Courses le'), findsNothing);
    expect(find.text('À acheter plus tard'), findsNothing);
  });

  testWidgets('a shopping date outside the calendar range still opens the date picker', (tester) async {
    await ouvrirCourses(tester, {...semaineAvecPeremption(), 'date_courses': '2019-01-01'});
    await tester.tap(find.bySemanticsIdentifier('date-courses'));
    await tester.pumpAndSettle();
    expect(find.text('Date des courses'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('the date picker offers exactly the dates the server accepts: a year back, three years ahead', () {
    // bc/peremption.ts : plageDesDates("2026-12-09") va du 2025-12-09 au 2029-12-08
    expect(plageDesDates(DateTime(2026, 12, 9, 15)), (DateTime(2025, 12, 9), DateTime(2029, 12, 8)));
  });
}
