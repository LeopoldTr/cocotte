import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/grand_champ.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/core/weeks.dart';
import 'package:batch_cooking/courses/depense.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/espaces.dart';
import 'fixtures/foyer.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

// La semaine 2026-W40 validée : session dimanche 27 sept., plan du lundi 28 au dimanche 4 oct.
Json validee({num? depense, bool coche = false, String? prevues}) => {
  // sans rapport, la liste ne se dit jamais finie
  'courses_prevues': ?prevues,
  ...semaineVide('2026-W40'),
  'menu': {'plats': <Object>[], 'session': <Object>[]},
  if (coche) ...{
    'rapport': {'courses': [{'nom': 'riz', 'achat': '1 kg'}, {'nom': 'ail', 'achat': '20 g'}]},
    'cochees': [{'nom': 'riz', 'achat': '1 kg', 'a_jour': true}],
  },
  'depense_reelle': depense,
};

AppState etat(DateTime today, {int? jourCourses, Json? week}) {
  final me = moiFixture();
  (me['foyer']['reglages'] as Json)
    ..['jour_courses'] = jourCourses
    ..['jours_off'] = [6, 7];
  return AppState(Api(), espace: 'e1', onLogout: () {}, today: today)
    ..me = me
    ..semaine = '2026-W40'
    ..week = week ?? validee();
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  group('dateDesCourses', () {
    test('sans jour des courses, le jour même de la session', () {
      for (var j = 0; j < 7; j++) {
        final session = DateTime(2026, 9, 21 + j);
        expect(dateDesCourses(session, null), session);
      }
    });

    test('le dernier jour des courses jusqu\'à la session incluse, quel que soit le jour de session', () {
      for (var j = 0; j < 7; j++) {
        final session = DateTime(2026, 9, 21 + j);
        for (var courses = 1; courses <= 7; courses++) {
          final d = dateDesCourses(session, courses);
          expect(d.weekday, courses);
          expect(session.difference(d).inDays, inInclusiveRange(0, 6));
        }
      }
      expect(dateDesCourses(DateTime(2026, 9, 27), 6), DateTime(2026, 9, 26));
      expect(dateDesCourses(DateTime(2026, 9, 27), 1), DateTime(2026, 9, 21));
      expect(dateDesCourses(DateTime(2026, 9, 30), 4), DateTime(2026, 9, 24));
      // à cheval sur le changement d'heure et de mois
      expect(dateDesCourses(DateTime(2026, 11, 1), 5), DateTime(2026, 10, 30));
    });
  });

  group('notification de la dépense', () {
    test('19 h le jour des courses, sinon le jour de la session ; les jours sans repas n\'y changent rien', () {
      expect(etat(DateTime(2026, 9, 26, 10)).rappelDepense, DateTime(2026, 9, 27, 19));
      expect(etat(DateTime(2026, 9, 26, 10), jourCourses: 6).rappelDepense, DateTime(2026, 9, 26, 19));
    });

    test('rien à programmer une fois le soir passé, sans plan validé ou la dépense notée', () {
      expect(etat(DateTime(2026, 9, 26, 19), jourCourses: 6).rappelDepense, isNull);
      expect(etat(DateTime(2026, 9, 26, 10), week: semaineVide('2026-W40')).rappelDepense, isNull);
      expect(etat(DateTime(2026, 9, 26, 10), week: validee(depense: 92)).rappelDepense, isNull);
    });

    test('programmée pour la semaine cible, annulée quand les rappels sont coupés', () {
      final rappels = FakeRappels();
      final s = AppState(Api(), espace: 'e1', onLogout: () {}, rappels: rappels, today: DateTime(2026, 9, 26, 10))
        ..me = moiFixture()
        ..semaine = '2026-W40'
        ..week = validee();
      s.programmerRappels();
      expect(rappels.depensesProgrammees.last, (DateTime(2026, 9, 27, 19), '2026-W40', '28 sept.'));
      s.rappelsCoupes = true;
      s.programmerRappels();
      expect(rappels.depensesProgrammees.last.$1, isNull);
    });

    test('la carte de Semaine prend le relais dès 19 h le jour des courses', () {
      expect(etat(DateTime(2026, 9, 26, 18, 59), jourCourses: 6, week: validee(coche: true)).depenseAttendue, isFalse);
      expect(etat(DateTime(2026, 9, 26, 19), jourCourses: 6, week: validee(coche: true)).depenseAttendue, isTrue);
      expect(etat(DateTime(2026, 9, 28, 9), jourCourses: 6, week: validee(depense: 92)).depenseAttendue, isFalse);
    });

    test('rien de coché : les courses ne sont peut-être pas faites, on attend le lendemain', () {
      expect(etat(DateTime(2026, 9, 26, 21), jourCourses: 6).depenseAttendue, isFalse);
      expect(etat(DateTime(2026, 9, 27, 8), jourCourses: 6).depenseAttendue, isTrue);
    });

    test('une semaine validée tard ne demande rien avant ses vraies courses', () {
      // le samedi habituel est passé quand elle est validée, le mercredi
      Json tard(bool coche) => validee(prevues: '2026-09-30', coche: coche);
      expect(etat(DateTime(2026, 9, 30, 12), jourCourses: 6, week: tard(false)).depenseAttendue, isFalse);
      expect(etat(DateTime(2026, 9, 30, 12), jourCourses: 6, week: tard(true)).depenseAttendue, isFalse);
      expect(etat(DateTime(2026, 9, 30, 19), jourCourses: 6, week: tard(true)).depenseAttendue, isTrue);
    });
  });

  Future<void> ouvrir(WidgetTester tester, DateTime today, {FakeRappels? rappels}) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(key: UniqueKey(), client: fakeServer(calls, withWeek: true, today: today), today: today, rappels: rappels));
    await tester.pumpAndSettle();
  }

  final carte = find.byType(DepenseAttendue);
  final titre = find.descendant(of: carte, matching: find.text('Combien as-tu dépensé\u00a0?'));

  testWidgets('le soir des courses passé, la carte demande la dépense et disparaît une fois notée', (tester) async {
    await ouvrir(tester, DateTime(2026, 9, 27, 18));
    expect(titre, findsNothing);
    await ouvrir(tester, DateTime(2026, 9, 28, 8));
    expect(titre, findsOneWidget);
    await tester.tap(find.text('Saisir'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '96,5');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(titre, findsNothing);
  });

  testWidgets('« Plus tard » cache la carte jusqu\'au lendemain', (tester) async {
    await ouvrir(tester, DateTime(2026, 9, 28, 20));
    await tester.tap(find.text('Plus tard'));
    await tester.pumpAndSettle();
    expect(titre, findsNothing);
    expect((await SharedPreferences.getInstance()).getString(await cleAffichee(DepenseAttendue.cle)), '2026-9-28');
    await ouvrir(tester, DateTime(2026, 9, 28, 22));
    expect(titre, findsNothing);
    await ouvrir(tester, DateTime(2026, 9, 29, 8));
    expect(titre, findsOneWidget);
  });

  testWidgets('toucher la notification ouvre la saisie de la semaine notifiée', (tester) async {
    final rappels = FakeRappels();
    await ouvrir(tester, DateTime(2026, 9, 27, 21), rappels: rappels);
    rappels.depenseDemandee.value = '2026-W40';
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(PageQuestion), matching: find.text('Combien as-tu dépensé\u00a0?')), findsOneWidget);
    expect(rappels.depenseDemandee.value, isNull);
  });

  testWidgets('le coût de la sélection dit qu\'il est ajusté sur les dépenses, seulement quand il l\'est', (tester) async {
    for (final (facteur, attendu) in [(1.12, findsOneWidget), (1, findsNothing)]) {
      tester.view.physicalSize = const Size(1200, 3000);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(BatchApp(key: UniqueKey(), client: fakeServer([], facteur: facteur), today: DateTime(2026, 9, 26)));
      await tester.pumpAndSettle();
      await toutesNosRecettes(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dinde tomate'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ajouter des portions : Dinde tomate'));
      await tester.pumpAndSettle();
      ScaffoldMessenger.of(tester.element(find.byType(NavigationBar))).hideCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.tap(find.text('C\'est bon'));
      await tester.pumpAndSettle();
      expect(find.text('Coût ajusté sur tes dépenses (×1,12).'), attendu);
    }
  });
}
