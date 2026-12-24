import 'package:http/testing.dart';

import 'etapes.dart';
import 'foyer.dart';
import 'semaines.dart';
import 'serveur.dart';

// Le foyer des maquettes : Camille tient le téléphone, Sam a le sien, Lina est une enfant allergique aux arachides.
Map<String, dynamic> camille() => personne('m1', 'Camille', profil: {'regime': 'omnivore'}, preferences: {'aime': ['citron vert']});
Map<String, dynamic> sam() => personne('m2', 'Sam', modifiable: false, retirable: false);
Map<String, dynamic> lina() => personne('m3', 'Lina', telephone: false, profil: {'part': .5, 'allergenes': ['arachides']}, preferences: {'exclus': ['champignon'], 'aime': ['carotte']});

const _icones = {
  'lentilles corail': 'brown-lentils',
  'épinards frais': 'spinach',
  'tomate': 'tomato',
  'lait de coco': 'milk',
  'oignon jaune': 'yellow-onion',
  'nouilles de blé': 'penne-rigate',
  'cacahuètes': 'raw-peanuts',
  'poivron rouge': 'red-bell-pepper',
  'blanc de poulet': 'chicken-breast-raw',
  'riz thaï': 'white-rice-bowl',
  'bœuf haché': 'beef-steak',
  'haricots rouges': 'dark-red-kidney-beans-canned',
  'maïs': 'corn',
  'cuisse de poulet': 'chicken-leg-raw',
  'pois chiches': 'chickpeas',
  'olives vertes': 'olive',
  'courgette': 'zucchini',
  'aubergine': 'eggplant',
  'quinoa': 'quinoa',
  'carotte': 'carrot',
  'champignon': 'white-button-mushroom',
  'citron vert': 'lime',
};

Map<String, Object?> _plat(String id, String nom, String cuisine, num prix, int min, List<(String, num, String)> ingredients, {List<String> allergenes = const [], Map<String, Object?> plus = const {}}) => {
  ...recette,
  'id': id,
  'nom': nom,
  'cuisine': cuisine,
  'cout_portion': prix,
  'description': 'Au riz thaï, sauce au citron vert',
  'ingredients': [for (final (nom, qte, unite) in ingredients) {'nom': nom, 'qte': qte, 'unite': unite}],
  'etapes': [
    etape([
      ['Émincer ', dose(200, 'g'), " d'oignon jaune, le faire revenir ", mesure(5, 'min'), " dans l'huile."],
    ], min: 10),
    etape([
      ['Ajouter le reste, couvrir, cuire ', mesure(min - 15, 'min'), ' à feu doux.'],
      ['Goûter, saler avec ', dose(5, 'g'), ' de sel.'],
    ], min: min - 10, minuteurs: [min - 15]),
  ],
  'frigo_jours': 4,
  'rangement': 'En boîte fermée au frigo.',
  'jour_j': 'Réchauffer 3 min au micro-ondes, avec une cuillère d\'eau.',
  'etiquettes': {'vegetarien': false, 'vegetalien': false, 'sans_porc': true, 'allergenes': allergenes, 'inconnus': <String>[], 'piquant': false},
  ...plus,
};

List<Map<String, Object?>> recettesDeLaTable() => [
  _plat('dahl', 'Dahl de lentilles corail', 'indienne', 1.73, 40, [('lentilles corail', 300, 'g'), ('lait de coco', 400, 'ml'), ('épinards frais', 200, 'g'), ('oignon jaune', 1, 'piece')], plus: {
    'etiquettes': {'vegetarien': true, 'vegetalien': true, 'sans_porc': true, 'allergenes': <String>[], 'inconnus': <String>[], 'piquant': true},
    'avis': [{'membre': 'Camille', 'avis': 'aime'}, {'membre': 'Sam', 'avis': 'aime'}],
    'avis_foyer': 'match',
    'memo': "Doubler l'ail, moins de sel pour Lina.",
    'co2_portion': .6,
    'co2_niveau': 'faible',
  }),
  _plat('nouilles', 'Nouilles sautées aux cacahuètes', 'thaïlandaise', 2.46, 45, [('nouilles de blé', 320, 'g'), ('blanc de poulet', 480, 'g'), ('poivron rouge', 300, 'g'), ('cacahuètes', 120, 'g')], allergenes: ['arachides', 'gluten']),
  _plat('chili', 'Chili de bœuf aux haricots rouges', 'mexicaine', 2.84, 47, [('bœuf haché', 500, 'g'), ('haricots rouges', 480, 'g'), ('maïs', 285, 'g'), ('tomate', 800, 'g')], plus: {
    'avis': [{'membre': 'Camille', 'avis': 'aime'}],
    'avis_foyer': 'a_convaincre',
  }),
  _plat('tajine', 'Tajine de poulet aux pois chiches', 'marocaine', 1.47, 68, [('cuisse de poulet', 900, 'g'), ('pois chiches', 480, 'g'), ('olives vertes', 100, 'g'), ('carotte', 300, 'g')]),
  _plat('thai', 'Poulet aux poivrons et riz thaï', 'thaïlandaise', 2.6, 45, [('blanc de poulet', 600, 'g'), ('riz thaï', 300, 'g'), ('poivron rouge', 450, 'g'), ('oignon jaune', 2, 'piece')]),
  _plat('ratatouille', 'Ratatouille et quinoa', 'française', 1.21, 45, [('courgette', 600, 'g'), ('aubergine', 500, 'g'), ('tomate', 400, 'g'), ('quinoa', 250, 'g')], plus: {
    'etiquettes': {'vegetarien': true, 'vegetalien': true, 'sans_porc': true, 'allergenes': <String>[], 'inconnus': <String>[], 'piquant': false},
  }),
];

// Une semaine à préparer où le dahl est choisi pour six parts
Map<String, Object?> semaineACommencer() => {
  ...semaineVide('2026-W40'),
  'portions': 6,
  'pas': 2,
  'propositions': [{'id': 'p1', 'recette': recettesDeLaTable().first, 'portions': 6, 'alertes': <String>[]}],
};

MockClient serveurTable({List<Map<String, Object?>>? recettes, List<String>? calls, Map<String, dynamic>? moi, List<Map<String, Object?>>? decouvrir}) {
  final reste = fakeServer(calls ?? [], moi: moi ?? moiFixture(membres: [camille(), sam(), lina()]));
  final fiches = recettes ?? recettesDeLaTable();
  return MockClient((r) async {
    final route = '${r.method} ${r.url.path}';
    return switch (route) {
      'GET /recettes' => json(fiches),
      'GET /decouvrir' => json(decouvrir ?? fiches.reversed.toList()),
      'GET /semaines/2026-W40' => json(semaineACommencer()),
      'GET /catalogue' => json([
        for (final MapEntry(key: nom, value: icone) in _icones.entries) {'nom': nom, 'alias': <String>[], 'unite': 'g', 'cat': 'legume', 'prix': 3, 'rayon': 'Fruits et légumes', 'placard': false, 'icone': icone, if (nom == 'cacahuètes') 'allergenes': ['arachides']},
      ]),
      _ when route.startsWith('PUT /recettes/') || route.startsWith('DELETE /recettes/') => json({'premier_match': false}),
      _ => await relayer(reste, r),
    };
  });
}
