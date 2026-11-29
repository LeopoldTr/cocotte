part of 'state.dart';

// Le ❤ de la fiche et les réponses de Découvrir : écrits hors de toute semaine, appliqués sur place sans relire les ~250 recettes.
mixin _Avis on ChangeNotifier {
  Api get api;
  Json? get me;
  List<Json> get recettes;
  List<Json> get membres;

  // le deck de goûts qui suit l'arrivée dans le foyer (fin du questionnaire ou « C'est parti »)
  bool premiersGouts = false;

  void finirPremiersGouts() {
    premiersGouts = false;
    notifyListeners();
  }

  // ceux qui votent pour le match du foyer : les membres avec téléphone, comme le serveur
  List<String> get votants => [for (final m in membres) if (m['telephone'] == true) m['nom'] as String];

  String? monAvis(Json r) => List<Json>.from(r['avis'] ?? const []).where((a) => a['membre'] == me?['membre']?['nom']).firstOrNull?['avis'] as String?;

  // vrai quand cet avis donne au foyer son tout premier match, à au moins deux votants : Cocotte le fête
  Future<bool> donnerAvis(Json r, String? avis) async {
    final id = r['id'] as String;
    final moi = me!['membre']['nom'];
    final premier = votants.length > 1 && !recettes.any((x) => x['avis_foyer'] == 'match');
    await (avis == null ? api.delete('/recettes/$id/avis') : api.put('/recettes/$id/avis', {'avis': avis}));
    // la carte de Découvrir et la recette de la bibliothèque sont deux objets
    for (final x in {r, ...recettes.where((x) => x['id'] == id)}) {
      x['avis'] = [
        ...List<Json>.from(x['avis'] ?? const []).where((a) => a['membre'] != moi),
        if (avis != null) {'membre': moi, 'avis': avis},
      ];
      x['avis_foyer'] = avisFoyer(List<Json>.from(x['avis']), votants);
    }
    notifyListeners();
    return premier && r['avis_foyer'] == 'match';
  }
}

// tous les votants aiment → match ; au moins un aime et personne n'a passé → à convaincre (bc/avis.ts)
String? avisFoyer(List<Json> avis, List<String> votants) {
  final vus = avis.where((a) => votants.contains(a['membre']));
  final aiment = {for (final a in vus) if (a['avis'] == 'aime') a['membre']}.length;
  if (aiment == 0) return null;
  if (aiment == votants.length) return 'match';
  return vus.any((a) => a['avis'] == 'passe') ? null : 'a_convaincre';
}
