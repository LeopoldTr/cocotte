// Ce que les bandes racontent d'un jour : noms courts, date limite du frigo, jour passé.
import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/semaine/repas_du_jour.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/foyer.dart';
import 'fixtures/plan.dart';

void main() {
  test('a dish name is cut at its first link word, and never empty', () {
    for (final (nom, court) in [
      ('Dahl de lentilles corail', 'dahl'),
      ('Poulet rôti et légumes', 'poulet rôti'),
      ('Curry d’aubergines', 'curry'),
      ('Pâtes à l\'ail', 'pâtes'),
      ('BBQ ribs', 'BBQ ribs'),
      ('À la bonne soupe', 'à la bonne soupe'),
      ('Shakshuka', 'shakshuka'),
    ]) {
      expect(nomCourt(nom), court);
    }
  });

  RepasDuJour lire(int jour, {DateTime? quand, List<Map<String, Object?>>? etiquettes}) {
    final semaine = {...semainePleine(), 'etiquettes': ?etiquettes};
    final s = AppState(Api(), espace: 'e1', onLogout: () {}, today: quand ?? DateTime(2026, 9, 29, 18))
      ..me = moiFixture()
      ..semaine = '2026-W40'
      ..week = semaine;
    return RepasDuJour(s, semaine, jour);
  }

  test('before its last step is ticked, a dish is not said ready to reheat', () {
    String? consigne(List<Map<String, Object?>> session) {
      final r = lire(2);
      (r.week['menu'] as Map)['session'] = session;
      return r.consigne(r.a('soir').single);
    }

    Map<String, Object?> etape(String plat, bool fait) => {'texte': 'Cuire.', 'pour': [plat], 'fait': fait};
    expect(consigne([etape('dahl', true), etape('dahl', false)]), 'Une fois cuisiné\u00a0: réchauffer 3 min au micro-ondes.');
    expect(consigne([etape('dahl', true), etape('chili', false)]), 'Réchauffer 3 min au micro-ondes.');
    // un menu importé sans déroulé : rien ne dit qu'il reste à cuisiner
    expect(consigne([]), 'Réchauffer 3 min au micro-ondes.');
  });

  test('the deadline comes from the server date, only on its day, and says whether the whole fridge is concerned', () {
    expect(lire(2).aFinir.$1, isEmpty);
    expect(lire(3).aFinir.$1, ['Dahl de lentilles corail', 'Chili aux haricots rouges', 'Tajine de poulet aux olives']);
    expect(lire(3).aFinir.$2, isTrue);
    final (noms, tous) = lire(3, etiquettes: [
      {'plat': 'dahl', 'nom': 'Dahl de lentilles corail', 'limite': '2026-09-30'},
      {'plat': 'chili', 'nom': 'Chili aux haricots rouges', 'limite': '2026-10-02'},
    ]).aFinir;
    expect((noms.single, tous), ('Dahl de lentilles corail', false));
  });

  test('a dish whose remainder is frozen announces no deadline once its fresh portions are eaten', () {
    (List<String>, bool) aFinir(String plat, String? congelateur) => lire(3, etiquettes: [
      {'plat': plat, 'nom': plat, 'limite': '2026-09-30', 'congelateur': congelateur},
    ]).aFinir;
    final mercredi = {for (final srv in lire(3).creneaux) if (srv.jour == 3 && !srv.congele) srv.id};
    final sert = mercredi.first;
    final neSertPas = lire(3).creneaux.map((srv) => srv.id).firstWhere((id) => !mercredi.contains(id));
    expect(aFinir(sert, 'congelé le lundi').$1, [sert]);
    expect(aFinir(neSertPas, 'congelé le lundi').$1, isEmpty);
    expect(aFinir(neSertPas, null).$1, [neSertPas]);
  });

  test('a past day thaws nothing; the reading names every meal in full', () {
    expect(lire(3).aSortir, hasLength(2));
    expect(lire(3, quand: DateTime(2026, 10, 1, 9)).aSortir, isEmpty);
    expect(lire(2).lecture, 'Mardi 29\u00a0sept., aujourd\'hui. Midi : Tajine de poulet aux olives, 1 portion. Soir : Dahl de lentilles corail, 2,5 portions');
    expect(lire(6).lecture, contains('Midi, rien pour Marie'));
  });
}
