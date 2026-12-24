import '../core/api.dart';

// la session d'abord, puis les recettes cuisinées le soir dans l'ordre de leur jour
List<Json> parJourDeCuisson(List<Json> plats) {
  int jour(Json p) => p['jour_cuisson'] as int? ?? 0;
  final tries = [...plats.indexed]..sort((a, b) => jour(a.$2) != jour(b.$2) ? jour(a.$2).compareTo(jour(b.$2)) : a.$1.compareTo(b.$1));
  return [for (final (_, p) in tries) p];
}

// La session lue pour un téléphone : étapes (avec ce qui attend d'être envoyé hors ligne), recettes, où en est l'autre cuisinier.
class Avancee {
  Avancee({required this.steps, required this.plats, required this.minuteurs, required this.moi, required this._horloge, required this._enAttente})
    : globauxParPlat = {
        for (final p in plats) p['id'] as String: [for (final (i, e) in steps.indexed) if (List<String>.from(e['pour'] ?? const []).contains(p['id'])) i],
      };

  final List<Json> steps;
  final List<Json> plats;
  final List<Json> minuteurs;
  final String? moi;
  // relue à chaque seconde par les comptes à rebours
  final DateTime Function() _horloge;
  DateTime get maintenant => _horloge();
  final Json Function(int n) _enAttente;
  // index globaux dans menu.session, par recette, dans l'ordre de la recette
  final Map<String, List<int>> globauxParPlat;

  bool fait(int i) {
    final o = _enAttente(i + 1);
    return o.containsKey('fait') ? o['fait'] == true : steps[i]['fait'] == true;
  }

  bool horsLigne(int i) => _enAttente(i + 1).isNotEmpty;

  // qui l'a cochée, quand c'est quelqu'un d'autre
  String? faitePar(int i) {
    final par = steps[i]['par'] as String?;
    return fait(i) && par != null && par != moi ? par : null;
  }

  int get faites => [for (var i = 0; i < steps.length; i++) i].where(fait).length;

  bool get terminee => steps.isNotEmpty && faites == steps.length;

  List<int> etapesDe(String plat) => globauxParPlat[plat] ?? const [];

  bool resteA(String plat) => etapesDe(plat).any((i) => !fait(i));

  Json? plat(String? id) => plats.where((p) => p['id'] == id).firstOrNull;

  // le minuteur lancé pour l'étape i, qu'il tourne encore ou qu'il ait sonné sans être arrêté
  Json? minuteurLie(int i) => minuteurs.where((m) => m['etape'] == i + 1).firstOrNull;

  // le compte à rebours qui se lit sur la cocotte d'une recette : le premier à sonner
  Json? minuteurDe(String plat) {
    Json? premier;
    for (final m in minuteurs) {
      final fin = DateTime.parse(m['fin'] as String);
      if (m['plat'] != plat || !fin.isAfter(maintenant)) continue;
      if (premier == null || fin.isBefore(DateTime.parse(premier['fin'] as String))) premier = m;
    }
    return premier;
  }

  // le minuteur qui surveille la cuisson de l'étape i, tant qu'il n'a pas sonné
  Json? cuisson(int i) =>
      minuteurs.where((m) => m['etape'] == i + 1 && DateTime.parse(m['fin'] as String).isAfter(maintenant)).firstOrNull;

  // la recette attend la fin d'une cuisson : sa prochaine étape à faire est au four ou sur le feu
  bool enCuisson(String plat) {
    final prochaine = etapesDe(plat).where((i) => !fait(i)).firstOrNull;
    return prochaine != null && cuisson(prochaine) != null;
  }

  // la recette de l'autre cuisinier : celle de la dernière étape qu'il a cochée, tant qu'il y reste à faire
  String? get recetteDeLautre {
    String? plat;
    var le = '';
    for (final e in steps) {
      final par = e['par'] as String?;
      final quand = e['le'] as String? ?? '';
      if (e['fait'] == true && par != null && par != moi && quand.compareTo(le) > 0) {
        le = quand;
        plat = List<String>.from(e['pour'] ?? const []).firstOrNull;
      }
    }
    return plat != null && resteA(plat) ? plat : null;
  }

  String? get nomDeLautre {
    final autre = recetteDeLautre;
    if (autre == null) return null;
    return steps.lastWhere((e) => List<String>.from(e['pour'] ?? const []).contains(autre) && e['par'] != null && e['par'] != moi)['par'] as String?;
  }

  // une recette à proposer : il y reste à faire, rien au four, pas celle de l'autre ; à défaut on accepte la sienne, puis une en cuisson
  String? proposee({String? sauf}) {
    final restantes = plats.map((p) => p['id'] as String).where((id) => id != sauf && resteA(id)).toList();
    final autre = recetteDeLautre;
    return restantes.where((id) => id != autre && !enCuisson(id)).firstOrNull ??
        restantes.where((id) => !enCuisson(id)).firstOrNull ??
        restantes.firstOrNull;
  }
}
