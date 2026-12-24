import 'package:batch_cooking/core/api.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'foyer.dart';
import 'serveur.dart';

final samedi = DateTime(2026, 9, 26);

// Camille crée le foyer ; Sam et Lina (une enfant, allergique) n'ont pas l'app.
List<Json> _personnes() => [
  personne('m1', 'Camille', profil: {
    'repas': ['emporter', 'maison', 'emporter', 'maison', 'maison', 'maison', 'emporter', 'maison', 'maison', null, null, null, null, null],
  }),
  personne('m2', 'Sam', telephone: false),
  personne('m3', 'Lina', telephone: false, profil: {
    'part': 0.5,
    'allergenes': ['arachides'],
  }),
];

MockClient serveurEntree() {
  final moi = nouveauFoyer(_personnes());
  (moi['foyer']['reglages'] as Json).addAll({
    'jours_off': [7],
    'jour_courses': 6,
    'lieu_courses': 'supermarche',
    'equipement': ['four', 'micro_ondes'],
    'cuisiniers': 1,
  });
  final serveur = fakeServer([], moi: moi);
  // un foyer tout neuf : aucune recette à montrer dans les assiettes
  return MockClient((r) async => r.url.path == '/recettes' ? json([]) : http.Response.fromStream(await serveur.send(http.Request(r.method, r.url)..headers.addAll(r.headers)..bodyBytes = r.bodyBytes)));
}
