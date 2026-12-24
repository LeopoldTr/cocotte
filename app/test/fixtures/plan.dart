import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'foyer.dart';
import 'semaines.dart';
import 'serveur.dart';

// Une semaine pleine, lue au milieu : lundi mangé, un seul plat par repas puis trois le même soir, une date limite, du congelé et un repas sans rien.
const _plats = {
  'dahl': ('Dahl de lentilles corail', ['lentille', 'épinard', 'tomate']),
  'chili': ('Chili aux haricots rouges', ['haricot rouge', 'maïs', 'tomate']),
  'tajine': ('Tajine de poulet aux olives', ['poulet', 'olive', 'carotte']),
  'patate': ('Patate douce rôtie au chou kale', ['patate douce', 'chou kale', 'pois chiche']),
};

const _icones = {
  'lentille': 'brown-lentils',
  'épinard': 'spinach',
  'tomate': 'tomato',
  'haricot rouge': 'dark-red-kidney-beans-canned',
  'maïs': 'corn',
  'poulet': 'chicken-leg-raw',
  'olive': 'olive',
  'carotte': 'carrot',
  'patate douce': 'sweet-potato',
  'chou kale': 'curly-kale',
  'pois chiche': 'chickpeas',
};

Map<String, Object?> _service(String moment, String id, num parts, {List<String> qui = const [], bool congele = false}) => {
  'moment': moment,
  'id': id,
  'plat': _plats[id]!.$1,
  'parts': parts,
  'mangeurs': qui,
  'congele': congele,
};

// lundi 28 septembre au dimanche 4 octobre 2026
Map<String, Object?> semainePleine() => {
  ...semaineVide('2026-W40'),
  'portions': 14,
  'depense_reelle': 87.5,
  'menu': {
    'plats': [
      for (final MapEntry(key: id, value: (nom, _)) in _plats.entries)
        {'id': id, 'nom': nom, 'portions': 4, 'jour_j': id == 'dahl' ? 'Réchauffer 3 min au micro-ondes.' : '', if (id == 'patate') 'jour_cuisson': 5},
    ],
    'non_couverts': [
      {
        'jour': 6,
        'moment': 'midi',
        'mangeurs': ['m2'],
      },
    ],
    'decalage': 0,
    'session': <Object>[],
  },
  'etiquettes': [
    for (final MapEntry(key: id, value: (nom, _)) in _plats.entries) {'plat': id, 'nom': nom, 'limite': id == 'patate' ? null : '2026-09-30', 'frigo': null, 'congelateur': null},
  ],
  'rapport': {
    'planning': [
      for (final (i, repas) in [
        [_service('midi', 'chili', 2), _service('soir', 'tajine', 2.5)],
        [_service('midi', 'tajine', 1), _service('soir', 'dahl', 2.5)],
        [_service('midi', 'chili', 1), _service('soir', 'tajine', 2.5)],
        [_service('midi', 'chili', 1, congele: true), _service('soir', 'tajine', 2.5, congele: true)],
        [
          _service('midi', 'dahl', 1),
          _service('soir', 'patate', 1, qui: ['m1']),
          _service('soir', 'chili', 1, qui: ['m2']),
          _service('soir', 'dahl', .5, qui: ['m3']),
        ],
        [_service('soir', 'patate', 2.5)],
      ].indexed)
        {'jour': i + 1, 'repas': repas},
    ],
  },
};

// [semaine] : ce que lit GET /semaines/2026-W40
MockClient serveurPlan([Map<String, Object?>? semaine]) {
  final reste = fakeServer([]);
  return MockClient(
    (r) async => switch ('${r.method} ${r.url.path}') {
      'GET /moi' => json(moiFixture()),
      'GET /semaines/2026-W40' => json(semaine ?? semainePleine()),
      'GET /catalogue' => json([
        for (final MapEntry(key: nom, value: icone) in _icones.entries) {'nom': nom, 'alias': <String>[], 'unite': 'g', 'cat': 'legume', 'prix': 3, 'rayon': 'Fruits et légumes', 'placard': false, 'icone': icone},
      ]),
      'GET /recettes' => json([
        for (final MapEntry(key: id, value: (nom, ingredients)) in _plats.entries)
          {
            ...recette,
            'id': id,
            'nom': nom,
            if (id == 'dahl') 'notes': [{'membre': 'Alex', 'semaine': '2026-W40', 'note': 'top'}],
            'ingredients': [for (final (i, n) in ingredients.indexed) {'nom': n, 'qte': 400 - i * 50, 'unite': 'g'}],
          },
      ]),
      _ => await relayer(reste, r),
    },
  );
}

// La page d'un jour, depuis sa bande ; d'un autre jour, on revient d'abord à la semaine. Temps avancé à la main : une session en cours s'anime sans fin.
Future<void> ouvrirLeJour(WidgetTester tester, String id) async {
  await retourSemaine(tester);
  final bande = find.byKey(ValueKey('jour-$id'));
  await tester.ensureVisible(bande);
  await tester.pump();
  await tester.tap(bande);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> retourSemaine(WidgetTester tester) async {
  if (find.byType(BackButton).evaluate().isEmpty) return;
  await tester.tap(find.byType(BackButton));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}
