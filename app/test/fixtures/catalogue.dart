import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'semaines.dart';
import 'serveur.dart';

// une recette du catalogue partagé, avec les avis du foyer et son match calculé par le serveur
Map<String, Object?> duCatalogue(String id, String nom, {List<Map<String, Object?>> avis = const [], String? avisFoyer}) => {
  ...recette,
  'id': id,
  'nom': nom,
  'auteur': null,
  'catalogue': true,
  'avis': avis,
  'avis_foyer': avisFoyer,
};

// une semaine dont la sélection est faite : les recettes données, 4 portions chacune
Map<String, Object?> semaineChoisie(List<Map<String, Object?>> recettes) => {
  ...semaineVide('2026-W40'),
  'portions': 4 * recettes.length,
  'propositions': [
    for (final (i, r) in recettes.indexed) {'id': 'p$i', 'recette': r, 'portions': 4},
  ],
  'apercu': {'cout': 40, 'session_min': 90, 'articles': 6, 'erreurs': <Object>[]},
};

// Le faux serveur du contrat, plus le catalogue : avis, /decouvrir, semaine affichée. [routes] passe avant tout et reçoit le corps.
// [calls] garde la requête avec ses paramètres : 'GET /decouvrir?n=15'.
MockClient serveurCatalogue(
  List<String> calls,
  List<Map<String, Object?>> corps, {
  List<Map<String, Object?>>? recettes,
  List<Map<String, Object?>> Function()? decouvrir,
  Map<String, Object?>? semaine,
  Map<String, http.Response Function(Object? body)> routes = const {},
  Map<String, dynamic>? moi,
}) {
  final serveur = fakeServer(<String>[], moi: moi);
  final liste = recettes ?? [Map<String, Object?>.from(recette)];
  return MockClient((r) async {
    final route = '${r.method} ${r.url.path}';
    calls.add(r.url.hasQuery ? '$route?${r.url.query}' : route);
    final body = r.body.isEmpty ? null : jsonDecode(r.body);
    if (r.method != 'GET') corps.add({route: body});
    if (routes[route] case final reponse?) return reponse(body);
    if (RegExp(r'^/recettes/[^/]+/avis$').hasMatch(r.url.path)) return r.method == 'DELETE' ? http.Response('', 204) : json(body as Object);
    return switch (route) {
      'GET /recettes' => json(liste),
      'GET /decouvrir' => json(decouvrir?.call() ?? const <Object>[]),
      'GET /semaines/2026-W40' when semaine != null => json(semaine),
      _ => relayer(serveur, r),
    };
  });
}
