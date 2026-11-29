import 'package:batch_cooking/core/weeks.dart';
import 'etapes.dart';

final recette = {
  'id': 'r1',
  'auteur': 'Alex',
  'nom': 'Dinde tomate',
  'cuisine': 'levantine',
  'portions': 4,
  'ingredients': [
    {'nom': 'filet de dinde', 'qte': 520, 'unite': 'g'},
  ],
  'etapes': [],
  'frigo_jours': 3,
  'congelable': true,
  'jour_j': '',
  'rangement': '',
  'cout_portion': 2.44,
  'nutrition': {'kcal': 456.2, 'proteines': 30, 'glucides': 40, 'lipides': 10, 'sucres': 2, 'fibres': 5, 'ags': 2, 'sel': 0.5},
  'etiquettes': {'vegetarien': false, 'vegetalien': false, 'sans_porc': true, 'allergenes': <String>[], 'piquant': false},
  'notes': [],
  'catalogue': false,
  'avis': [],
  'avis_foyer': null,
};

// vegan, piquant, avec trois allergènes : ce que sa carte doit dire sans qu'on l'ouvre
final satay = {
  ...recette,
  'id': 'r2',
  'nom': 'Tofu satay',
  'cuisine': 'thaïlandaise',
  'frigo_jours': 2,
  'cout_portion': 1.8,
  'etiquettes': {
    'vegetarien': true,
    'vegetalien': true,
    'sans_porc': true,
    'allergenes': ['arachides', 'soja', 'fruits_a_coque'],
    'piquant': true,
  },
};

// la dinde est choisie alors qu'Marie est végétarienne ; le satay attend, avec l'allergie d'Emma
Map<String, Object?> semaineAvecAlertes() => {
  ...semaineVide('2026-W40'),
  'portions': 4,
  'propositions': [
    {
      'id': 'p1',
      'recette': recette,
      'portions': 4,
      'alertes': ['Marie est végétarienne : filet de dinde'],
    },
    {
      'id': 'p2',
      'recette': satay,
      'portions': 0,
      'alertes': ['allergie d\'Emma : arachides'],
    },
  ],
  'apercu': {
    'cout': 9.8,
    'session_min': 40,
    'articles': 1,
    'erreurs': [
      {'code': 'exclu', 'bloquante': true, 'texte': 'Dinde tomate : filet de dinde — Marie (végétarienne)'},
    ],
  },
};

// une semaine validée dont la liste de courses rappelle les allergies du foyer sur les produits emballés
Map<String, Object?> semaineAvecCourses() => {
  ...semaineVide('2026-W40'),
  'portions': 4,
  'menu': {
    'plats': [
      {'id': 'r2', 'nom': 'Tofu satay', 'portions': 4, 'jours': [1, 2], 'repas': ['midi', 'soir'], 'frigo_jours': 2, 'congelable': true},
    ],
    'session': <Object>[],
  },
  'rapport': {
    'paid': 6.7,
    'courses': [
      {
        'nom': 'tahini',
        'rayon': 'Épicerie du monde',
        'besoin': '80 g',
        'achat': '1 pot',
        'surplus': true,
        'cout': 3.5,
        'verifier': ['fruits_a_coque', 'arachides'],
      },
      {'nom': 'tomate', 'rayon': 'Fruits et légumes', 'besoin': '1 kg', 'achat': '1 kg', 'surplus': false, 'cout': 3.2, 'verifier': <String>[]},
    ],
    'placard': [
      {
        'nom': 'cumin',
        'quantite': '6 g',
        'verifier': ['arachides'],
      },
      {'nom': 'ail', 'quantite': '20 g', 'verifier': <String>[]},
    ],
    'repartition': <Object>[],
  },
  'restes': [
    {'nom': 'riz basmati', 'quantite': '700 g', 'conseil': 'au placard, bien fermé'},
    {'nom': 'abricot sec', 'quantite': '130 g (~16 pièces)', 'conseil': 'au placard, bien fermé'},
    {'nom': 'semoule de couscous', 'quantite': '640 g', 'conseil': 'au placard, bien fermé'},
    {'nom': 'parmesan', 'quantite': '190 g', 'conseil': 'au frigo, jusqu\'à la date, 3 jours une fois ouvert'},
  ],
};

// Les deux étapes de la recette de la dinde, pour un plat servi à 6 (la recette de base fait 4 portions) : les doses montent.
List<Map<String, Object?>> orchestree() => [
  etape([
    ['Couper ', dose(300, 'g'), ' de poivron rouge en lamelles de 5 mm.'],
  ], min: 8, pour: ['dinde']),
  etape([
    ['Enfourner la dinde et les lamelles de poivron ', mesure(30, 'min'), ' à ', mesure(200, '°C'), '.'],
  ], min: 32, pour: ['dinde'], minuteurs: [30]),
];

// depart : jour de la semaine du jour 1 du plan (lundi par défaut, session le dimanche), debut_plan sa date, comme le serveur
Map<String, Object?> semaineVide(String semaine, {int depart = 1}) => {
  'semaine': semaine,
  'depart': depart,
  'debut_plan': debutDuPlan(semaine, depart).toIso8601String().substring(0, 10),
  'objectif': 20,
  'budget': 100,
  'portions': 0,
  'apercu': null,
  'propositions': <Object>[],
  'menu': null,
  'rapport': null,
  'session_statut': null,
  'session_erreurs': <String>[],
};
