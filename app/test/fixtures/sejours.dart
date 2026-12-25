import 'dart:convert';

import 'package:http/testing.dart';

import 'foyer.dart';
import 'plan.dart';
import 'semaines.dart';
import 'serveur.dart';

// La maison (Alex, Marie, Emma allergique aux arachides) et un séjour, du mercredi 30 septembre au soir au vendredi 2 octobre midi.
const datesChalet = {
  'debut': {'jour': '2026-09-30', 'moment': 'soir'},
  'fin': {'jour': '2026-10-02', 'moment': 'midi'},
};

Map<String, String> maisonEtChalet({String actif = 'e1'}) => {
  'espaces': jsonEncode({
    'actif': actif,
    'liste': [
      {'id': 'e1', 'jeton': 'tok', 'nom': 'Maison', 'foyer': 'f1', 'code': 'ABCDEFGH'},
      {'id': 'e2', 'jeton': 'chalet', 'nom': 'Le chalet', 'foyer': 'f2', 'code': 'CHALET26', 'sejour': datesChalet, 'personnes': ['Alex', 'Marie', 'Emma', 'Noé']},
    ],
  }),
};

List<Map<String, dynamic>> _gens() => [alex(), marie(), personne('m3', 'Emma', telephone: false, profil: {'part': 0.5, 'allergenes': ['arachides']})];

Map<String, dynamic> maisonMoi() {
  final moi = moiFixture(membres: _gens(), evenements: []);
  return moi..['foyer'] = {...moi['foyer'] as Map<String, dynamic>, 'nom': 'Maison', 'sejour': null};
}

Map<String, dynamic> chaletMoi() {
  final moi = moiFixture(membres: _gens(), evenements: []);
  final foyer = moi['foyer'] as Map<String, dynamic>;
  return moi..['foyer'] = {...foyer, 'id': 'f2', 'nom': 'Le chalet', 'code': 'CHALET26', 'sejour': {'id': 'f2', ...datesChalet, 'annule': false}, 'reglages': {...foyer['reglages'] as Map<String, dynamic>, 'jour_session': 7}};
}

Map<String, Object?> _absent(int jour, String moment, List<String> noms, bool vide) => {'jour': jour, 'moment': moment, 'noms': noms, 'vide': vide};
const _tous = ['Alex', 'Marie', 'Emma'];

// toute la semaine ailleurs
Map<String, Object?> semaineSansPersonne() => {
  ...semaineVide('2026-W40'),
  'objectif': 0,
  'absents': [for (var j = 1; j <= 7; j++) for (final m in const ['midi', 'soir']) _absent(j, m, _tous, true)],
};

// la semaine pleine, vidée de mercredi soir à vendredi midi, avec ce qui ne tiendra pas jusqu'au retour
Map<String, Object?> semaineDepart() {
  final pleine = semainePleine();
  final jours = (pleine['rapport']! as Map)['planning'] as List;
  bool parti(int jour, Object? moment) => (jour == 3 && moment == 'soir') || jour == 4 || (jour == 5 && moment == 'midi');
  return {
    ...pleine,
    'objectif': 20,
    'rapport': {
      'planning': [
        for (final j in jours.cast<Map<String, Object?>>()) {'jour': j['jour'], 'repas': [for (final r in (j['repas']! as List).cast<Map<String, Object?>>()) if (!parti(j['jour']! as int, r['moment'])) r]},
      ],
    },
    'absents': [_absent(2, 'midi', ['Marie'], false), _absent(3, 'soir', _tous, true), _absent(4, 'midi', _tous, true), _absent(4, 'soir', _tous, true), _absent(5, 'midi', _tous, true)],
    'avant_depart': {
      ...{'depart': datesChalet['debut'], 'retour': {'jour': '2026-10-02', 'moment': 'soir'}},
      'plats': [{'nom': 'Chili aux haricots rouges', 'parts': 2, 'jusqu_au': '2026-10-01', 'congelable': true}],
      'articles': [{'nom': 'crème fraîche', 'quantite': '10 cl', 'jusqu_au': '2026-10-02'}],
    },
  };
}

// la semaine validée du chalet : rien avant l'arrivée du mercredi soir ni après le départ du vendredi midi
Map<String, Object?> semaineChalet() {
  final pleine = semainePleine();
  final jours = (pleine['rapport']! as Map)['planning'] as List;
  bool ici(int jour, Object? moment) => (jour == 3 && moment == 'soir') || jour == 4 || (jour == 5 && moment == 'midi');
  return {
    ...pleine,
    'objectif': 16,
    'sejour': {'id': 'f2', ...datesChalet, 'annule': false},
    'rapport': {
      'planning': [
        for (final j in jours.cast<Map<String, Object?>>()) {'jour': j['jour'], 'repas': [for (final r in (j['repas']! as List).cast<Map<String, Object?>>()) if (ici(j['jour']! as int, r['moment'])) r]},
      ],
    },
    'absents': [for (var j = 1; j <= 7; j++) for (final m in const ['midi', 'soir']) if (!ici(j, m)) _absent(j, m, _tous, true)],
  };
}

// les changements que rend l'annulation du chalet
const changementsChalet = [
  {'foyer': {'id': 'f1', 'nom': 'Maison'}, 'semaine': '2026-W40', 'textes': ['Alex sera là : 4 repas à prévoir, de mercredi soir à vendredi midi']},
];

// Un serveur par jeton : « tok » la maison, « chalet » le séjour ; les séjours créés rejoignent la liste ; sans [dates], le chalet est un foyer relié d'avant les séjours. [semaine] : la 2026-W40 de la maison, [duChalet] celle du séjour.
MockClient serveurSejours({List<String>? calls, List<Map<String, Object?>>? corps, Map<String, Object?>? semaine, Map<String, Object?>? duChalet, bool dates = true}) {
  final moiChalet = chaletMoi();
  if (!dates) (moiChalet['foyer'] as Map)['sejour'] = null;
  final maison = serveurPlan(semaine), chalet = fakeServer([], moi: moiChalet);
  final crees = <Map<String, Object?>>[];
  var annule = false;
  Map<String, Object?>? places = dates ? datesChalet : null;
  return MockClient((r) async {
    final route = '${r.method} ${r.url.path}';
    final la = r.headers['authorization'] == 'Bearer chalet';
    calls?.add(route);
    if (r.method != 'GET') corps?.add({route: r.body.isEmpty ? null : jsonDecode(r.body)});
    final seul = {'id': 'f2', 'nom': 'Le chalet', 'code': 'CHALET26', 'sejour': places == null ? null : {...places!, 'etat': annule ? 'annule' : 'a_venir'}, 'personnes': ['Alex', 'Marie', 'Emma', 'Noé']};
    final maisonVue = {'id': 'f1', 'nom': 'Maison', 'code': 'ABCDEFGH', 'sejour': null, 'personnes': _tous};
    return switch (route) {
      'GET /moi/espaces' => json({'espaces': la ? [maisonVue, ...crees] : [seul, ...crees], 'ici': la ? seul : maisonVue}),
      'GET /moi' when !la => json(maisonMoi()),
      'GET /semaines/2026-W40' when la && duChalet != null => json(duChalet),
      'POST /moi/sejours' => () {
        final b = jsonDecode(r.body) as Map<String, dynamic>;
        final foyer = {'id': 'f3', 'nom': b['nom'], 'code': 'LAMER026', 'sejour': {'debut': b['debut'], 'fin': b['fin']}, 'personnes': ['Alex', 'Emma', 'Noé']};
        crees.add(foyer);
        return json({'foyer': foyer, 'membre': {'id': 'x', 'nom': 'Alex'}, 'jeton': 'chalet', 'chevauche': <Object>[]}, 201);
      }(),
      'GET /foyer/sejour' => json({'sejour': places, 'maison': [for (final m in _gens()) {'id': m['id'], 'nom': m['nom']}]}),
      'PUT /foyer/sejour' => () {
        final b = jsonDecode(r.body) as Map<String, dynamic>;
        places = {'debut': b['debut'], 'fin': b['fin']};
        (moiChalet['foyer'] as Map)['sejour'] = {'id': 'f2', ...places!, 'annule': false};
        return json({'sejour': {...places!, 'annule': false}, 'chevauche': <Object>[], 'changements': <Object>[]});
      }(),
      'POST /foyer/sejour/annuler' => () {
        annule = true;
        return json({'sejour': {...datesChalet, 'annule': true}, 'chevauche': <Object>[], 'changements': changementsChalet});
      }(),
      'POST /moi/espaces/relier' => json({'espaces': <Object>[]}),
      _ => await relayer(la ? chalet : maison, r),
    };
  });
}
