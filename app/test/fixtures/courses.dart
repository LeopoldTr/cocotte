import 'dart:convert';

import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/ui.dart';
import 'package:batch_cooking/courses/achats.dart';
import 'package:batch_cooking/courses/ligne.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'foyer.dart';
import 'semaines.dart';
import 'serveur.dart';

// Une liste de courses pleine, à moitié faite, avec les vrais dessins : celle des captures.
const _icones = {
  'épinards frais': 'spinach',
  'carotte': 'carrot',
  'oignon jaune': 'yellow-onion',
  'tomate': 'tomato',
  'patate douce': 'sweet-potato',
  'filet de dinde': 'chicken-breast-raw',
  'bœuf haché 5 %': 'beef-steak',
  'cuisse de poulet': 'chicken-leg-raw',
  'riz basmati': 'white-rice-bowl',
  'lentilles corail': 'brown-lentils',
  'cumin': 'cumin-seeds',
  'paprika': 'red-paprika-powder',
  'huile d\'olive': 'olive-oil',
};

Json _article(String nom, String rayon, String achat, num cout, List<String> recettes, {List<String> verifier = const []}) => {
  'nom': nom,
  'rayon': rayon,
  'besoin': achat,
  'achat': achat,
  'surplus': false,
  'cout': cout,
  'verifier': verifier,
  'recettes': [
    for (final r in recettes) {'recette': r, 'quantite': achat},
  ],
};

Json coursesPleines({Iterable<String> pris = const ['carotte', 'oignon jaune', 'tomate', 'patate douce'], List<Json> ajouts = const []}) {
  const legumes = 'Fruits et légumes', boucherie = 'Boucherie', epicerie = 'Épicerie';
  const dahl = 'Dahl de lentilles corail', chili = 'Chili aux haricots rouges', tajine = 'Tajine de poulet aux olives';
  final courses = [
    _article('épinards frais', legumes, '2 × 400 g', 5.8, [dahl]),
    _article('carotte', legumes, '1 kg', 1.9, [tajine]),
    _article('oignon jaune', legumes, '750 g', 1.5, [dahl, chili]),
    _article('tomate', legumes, '1 kg', 3.2, [chili]),
    _article('patate douce', legumes, '1 kg', 2.9, [dahl]),
    _article('filet de dinde', boucherie, '3 × 300 g', 14.4, [chili]),
    _article('bœuf haché 5 %', boucherie, '2 × 350 g', 11.2, [chili]),
    _article('cuisse de poulet', boucherie, '1 kg', 7.9, [tajine]),
    _article('riz basmati', epicerie, '1 kg', 3.1, [chili, tajine], verifier: ['arachides']),
    _article('lentilles corail', epicerie, '500 g', 2.4, [dahl], verifier: ['arachides']),
  ];
  return {
    ...semaineAvecCourses(),
    'date_courses': '2026-09-26',
    'cochees': [
      for (final c in courses)
        if (pris.contains(c['nom'])) {'nom': c['nom'], 'achat': c['achat'], 'par': 'Marie', 'acheter': false, 'a_jour': true},
    ],
    'ajouts': ajouts,
    'rapport': {
      'paid': 54.3,
      'courses': courses,
      'placard': [
        for (final (nom, quantite) in [('cumin', '6 g'), ('paprika', '4 g'), ('huile d\'olive', '40 ml')])
          {'nom': nom, 'rayon': 'Épices', 'quantite': quantite, 'achat': quantite, 'cout': 1, 'acheter': false, 'verifier': <String>[]},
      ],
      'repartition': <Object>[],
    },
  };
}

// [horsLigne] : les coches ne partent plus
MockClient serveurCourses(Json semaine, {bool Function()? horsLigne}) {
  final reste = fakeServer([]);
  var semaineServeur = semaine;
  return MockClient((r) async {
    if (r.method == 'PUT' && r.url.path.startsWith('/semaines/2026-W40/courses/')) {
      if (horsLigne?.call() ?? false) throw http.ClientException('hors ligne');
      final reponse = {'nom': r.url.pathSegments.last, 'coche': (jsonDecode(r.body) as Json)['coche'], 'achat': '1 kg', 'acheter': false, 'par': 'Alex'};
      semaineServeur = mergerCoche(semaineServeur, reponse);
      return json(reponse);
    }
    return switch ('${r.method} ${r.url.path}') {
      'GET /moi' => json(moiFixture()),
      'GET /semaines/2026-W40' => json(semaineServeur),
      'GET /recettes' => json([recette, satay]),
      'GET /catalogue' => json([
        for (final MapEntry(key: nom, value: icone) in _icones.entries) {'nom': nom, 'alias': <String>[], 'unite': 'g', 'cat': 'legume', 'prix': 3, 'rayon': 'Épicerie', 'placard': false, 'icone': icone},
      ]),
      _ => await relayer(reste, r),
    };
  });
}

Future<void> allerAuxCourses(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('onglet-courses')));
  await tester.pumpAndSettle();
}

// la ligne d'un article, à prendre ou déjà pris
Finder ligneDe(String nom) => find.widgetWithText(LigneArticle, nom);

bool estCoche(WidgetTester tester, String nom) => tester.widget<LigneArticle>(ligneDe(nom).first).coche;

// déplie ce qui est déjà pris dans un rayon ou une recette
Future<void> ouvrirPris(WidgetTester tester, String titre) async {
  final pris = find.bySemanticsIdentifier('pris-${repere(titre)}');
  await tester.ensureVisible(pris);
  await tester.pumpAndSettle();
  await tester.tap(pris);
  await tester.pumpAndSettle();
}
