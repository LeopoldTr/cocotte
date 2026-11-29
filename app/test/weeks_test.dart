import 'package:batch_cooking/core/weeks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('half portions are written with a French decimal comma', () {
    expect([partsTexte(2.5), partsTexte(2.0), partsTexte(1)], ['2,5', '2', '1']);
    expect([decimal(2.5, 1), decimal(3, 2)], ['2,5', '3,00']);
  });

  test('from friday on, the app prepares the next week', () {
    expect(targetWeek(DateTime(2026, 9, 26)), '2026-W40');
    expect(targetWeek(DateTime(2026, 9, 28)), '2026-W40');
    expect(targetWeek(DateTime(2026, 9, 23)), '2026-W39');
    expect(targetWeek(DateTime(2026, 9, 24)), '2026-W39');
    expect(targetWeek(DateTime(2026, 9, 25)), '2026-W40');
    expect(targetWeek(DateTime(2026, 12, 27)), '2026-W53');
    expect(targetWeek(DateTime(2027, 1, 1)), '2027-W01');
    // la nuit du passage à l'heure d'hiver dure 25 h (le gate tourne en Europe/Paris)
    expect(targetWeek(DateTime(2026, 10, 24)), '2026-W44');
    expect(semaineDu('2026-W42'), 'Semaine du 12 oct.');
  });

  test('the plan starts the day after the session, and the next one is prepared from 2 days before its session', () {
    // session samedi : la semaine 43 va du dimanche 18 au samedi 24 octobre
    expect(debutDuPlan('2026-W43', departDe(6)), DateTime(2026, 10, 18));
    expect(debutDuPlan('2026-W43', departDe(7)), DateTime(2026, 10, 19));
    expect(debutDuPlan('2026-W43', departDe(4)), DateTime(2026, 10, 16));
    expect(debutDuPlan('2026-W43', departDe(3)), DateTime(2026, 10, 22));
    expect(targetWeek(DateTime(2026, 10, 14), depart: 7), '2026-W42');
    expect(targetWeek(DateTime(2026, 10, 15), depart: 7), '2026-W43');
    expect(targetWeek(DateTime(2026, 10, 21), depart: 7), '2026-W43');
    // session mardi : le plan de la semaine 44 commence le mercredi 28, on le prépare dès le dimanche 25
    expect(targetWeek(DateTime(2026, 10, 24), depart: 3), '2026-W43');
    expect(targetWeek(DateTime(2026, 10, 25), depart: 3), '2026-W44');
    final semaine = {'semaine': '2026-W43', 'depart': 7, 'debut_plan': '2026-10-18'};
    expect([jourDuPlan(semaine, DateTime(2026, 10, 17)), jourDuPlan(semaine, DateTime(2026, 10, 18, 23)), jourDuPlan(semaine, DateTime(2026, 10, 24))], [null, 1, 7]);
    expect([nomDuJour(semaine, 1), jourDe(semaine, 2), jourDe(semaine, 0)], ['Dimanche', 'lundi', 'samedi']);
    expect(semaineDu('2026-W43', debutPlan(semaine)), 'Semaine du 18 oct.');
    // une réponse d'avant debut_plan commence lundi
    expect(debutPlan({'semaine': '2026-W43'}), DateTime(2026, 10, 19));
  });

  test('weeks shift across the year boundary', () {
    expect(shiftWeek('2026-W53', 1), '2027-W01');
    expect(shiftWeek('2027-W01', -1), '2026-W53');
  });
}
