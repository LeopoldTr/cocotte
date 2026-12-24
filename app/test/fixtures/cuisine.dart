import 'package:batch_cooking/core/api.dart';
import 'package:http/testing.dart';

import 'etapes.dart';
import 'plan.dart';
import 'semaines.dart';
import 'serveur.dart';

final dimanche = DateTime(2026, 9, 27, 15, 26);

Json ingredient(String cle, [String? texte]) => {'texte': texte ?? cle, 'ingredient': cle};

const _icones = {
  'lentilles corail': 'brown-lentils',
  'tomate': 'tomato',
  'lait de coco': 'milk',
  'oignon jaune': 'yellow-onion',
  'ail': 'garlic-bulb',
  'gingembre': 'ginger-root',
  'miel': 'honey',
  'sauce soja': 'soy-sauce',
  'piment en flocons': 'chili-flakes',
  'épinards frais': 'spinach',
  'haricot rouge': 'dark-red-kidney-beans-canned',
  'poulet': 'chicken-leg-raw',
  'carotte': 'carrot',
  'patate douce': 'sweet-potato',
};

const _plats = {
  'dinde': ('Dinde au riz et aux carottes', ['carotte', 'poulet']),
  'chili': ('Chili aux haricots rouges', ['haricot rouge', 'tomate', 'oignon jaune']),
  'dahl': ('Dahl de lentilles corail', ['lentilles corail', 'épinards frais', 'tomate']),
  'porc': ('Porc laqué au miel', ['miel', 'gingembre', 'ail']),
  'patate': ('Patate douce rôtie', ['patate douce', 'épinards frais']),
};

// La session au milieu : une recette finie, une au feu, le dahl à l'étape des trois doses, le porc et ses six doses, une prise par Sam.
List<Json> session({bool finie = false}) => [
  etape([
    ['Cuire la dinde.'],
  ], pour: ['dinde'], fait: true),
  etape([
    ['Laisser mijoter ', mesure(30, 'min'), ' à feu doux.'],
  ], pour: ['chili'], minuteurs: [30], fait: finie),
  {
    ...etape([
      ['Émincer ', ingredient('oignon jaune', 'les oignons'), ' finement.'],
    ], pour: ['dahl'], min: 6, fait: true),
    'par': 'Alex',
    'le': '2026-09-27T12:00:00Z',
  },
  etape([
    ['Verser ', dose(300, 'g'), ' de ', ingredient('lentilles corail'), ', ', dose(300, 'g'), ' de ', ingredient('tomate', 'tomate en dés'), ' et ', dose(400, 'ml'), ' de ', ingredient('lait de coco'), '.'],
    ['Couvrir et laisser mijoter ', mesure(20, 'min'), ' à feu doux.'],
  ], pour: ['dahl'], min: 25, minuteurs: [20], fait: finie),
  etape([
    ['Ajouter ', ingredient('épinards frais', 'les épinards'), ' et mélanger.'],
  ], pour: ['dahl'], min: 3, fait: finie),
  etape([
    ['Mélanger ', dose(3, 'cs'), ' de ', ingredient('sauce soja'), ', ', dose(2, 'cs'), ' de ', ingredient('miel'), ', ', dose(40, 'g'), ' de ', ingredient('gingembre', 'gingembre râpé'), ', 4 gousses d\'', ingredient('ail'), ' et ', dose(1, 'cc'), ' de ', ingredient('piment en flocons'), '.'],
    ['Mariner le porc avec.'],
  ], pour: ['porc'], min: 8, fait: finie),
  etape([
    ['Enfourner ', mesure(40, 'min'), ' à ', mesure(200, '°C'), '.'],
  ], pour: ['porc'], min: 45, minuteurs: [40], fait: finie),
  {
    ...etape([
      ['Couper ', ingredient('patate douce', 'les patates douces'), '.'],
    ], pour: ['patate'], fait: true),
    'par': 'Sam',
    'le': '2026-09-27T13:00:00Z',
  },
  etape([
    ['Rôtir.'],
  ], pour: ['patate'], fait: finie),
];

Json minuteur(String id, String plat, int etape, Duration reste) => {
  'id': id,
  'nom': '${_plats[plat]!.$1} étape 1',
  'plat': plat,
  'etape': etape,
  'fin': dimanche.add(reste).toIso8601String(),
};

MockClient serveurCuisine({List<Json>? minuteurs, List<Json>? etapes, bool finie = false}) {
  final semaine = {
    ...semainePleine(),
    'menu': {
      'plats': [
        for (final MapEntry(key: id, value: (nom, _)) in _plats.entries) {'id': id, 'nom': nom, 'portions': id == 'dahl' ? 6 : 4},
      ],
      'session': etapes ?? session(finie: finie),
      'non_couverts': <Object>[],
    },
    'minuteurs': finie ? <Object>[] : minuteurs ?? [minuteur('m1', 'chili', 2, const Duration(minutes: 12, seconds: 40))],
    'etiquettes': [
      for (final MapEntry(key: id, value: (nom, _)) in _plats.entries)
        {'plat': id, 'nom': nom, 'frigo': 'à finir mercredi 30 septembre au soir', 'congelateur': id == 'chili' ? '2 portions congelées le 27 septembre' : null},
    ],
  };
  final reste = serveurPlan(semaine);
  return MockClient(
    (r) async => switch ('${r.method} ${r.url.path}') {
      'GET /catalogue' => json([
        for (final MapEntry(key: nom, value: icone) in _icones.entries) {'nom': nom, 'alias': <String>[], 'unite': 'g', 'cat': 'legume', 'prix': 3, 'rayon': 'Épicerie', 'placard': false, 'icone': icone},
      ]),
      'GET /recettes' => json([
        for (final MapEntry(key: id, value: (nom, ingredients)) in _plats.entries)
          {
            ...recette,
            'id': id,
            'nom': nom,
            'portions': 4,
            if (id == 'dahl') 'memo': 'Moins de sel, et doubler l\'ail',
            'ingredients': [for (final (i, n) in ingredients.indexed) {'nom': n, 'qte': 400 - i * 50, 'unite': 'g'}],
          },
      ]),
      _ => await relayer(reste, r),
    },
  );
}
