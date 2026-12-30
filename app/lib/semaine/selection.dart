import '../core/api.dart';
import '../core/state.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../recettes/allergies.dart';

// Ce qui empêche de valider : le plat en cause, ou aucun quand ça touche toute la semaine
typedef Blocage = ({String titre, List<String> details, String? plat});

// La sélection d'une semaine telle qu'affichée : les portions touchées avant la réponse du serveur, puis les siennes.
class SelectionSemaine {
  SelectionSemaine(this.s, this.week, this.local) : propositions = {for (final p in List<Json>.from(week['propositions'])) p['recette']['id'] as String: p};

  final AppState s;
  final Json week;
  final Map<String, int> local;
  final Map<String, Json> propositions;

  int portions(String id) => local[id] ?? (propositions[id]?['portions'] as int? ?? 0);

  // choisie côté serveur
  bool enregistree(Json r) => (propositions[r['id']]?['portions'] as int? ?? 0) > 0;

  Iterable<int> get _choisies => {...propositions.keys, ...local.keys}.map(portions).where((n) => n > 0);
  int get total => _choisies.fold(0, (a, n) => a + n);
  int get plats => _choisies.length;

  // Ce qui ne va pas avec un plat, dit avant de l'ajouter. Le serveur relit celles de la semaine ; pour une aimée pas encore dans la semaine, ses allergènes et ceux du foyer.
  List<String> alertes(Json r) => [
    if (propositions[r['id']]?['alertes'] case final List alertes)
      ...List<String>.from(alertes)
    else
      for (final m in s.membres)
        for (final a in List<String>.from(m['profil']?['allergenes'] ?? const []))
          if ((r['etiquettes']?['allergenes'] as List?)?.contains(a) == true) traduction.semAllergiePlat(m['nom'] as String, s.referentiel.allergene(a)),
    if (propositions[r['id']]?['alertes'] == null) ...aEviter(r),
    // ponytail: un soir mal choisi se reconnaît au nom du plat dans la phrase du serveur ; un format qui l'omettrait ne perd que cette phrase
    for (final e in textes(week['apercu']?['alertes']))
      if (e.contains(r['nom'] as String)) e,
  ];

  List<Blocage> blocages(AppLocalizations t) {
    final apercu = week['apercu'] as Json?;
    final allergies = [for (final a in List<Json>.from(apercu?['allergies'] ?? const [])) if (a['ok'] == false) a];
    final parPlat = <String, Blocage>{};
    for (final a in allergies) {
      final id = a['plat'] as String;
      parPlat[id] = (titre: parPlat[id]?.titre ?? a['titre'] as String, details: [...?parPlat[id]?.details, if (parPlat[id] != null) a['titre'] as String, a['detail'] as String], plat: id);
    }
    final generales = <String>[];
    for (final e in List<Json>.from(apercu?['erreurs'] ?? const []).where((e) => e['bloquante'] == true)) {
      // déjà dite, avec son plat
      if (e['code'] == 'allergene' && allergies.isNotEmpty) continue;
      final texte = e['texte'] as String;
      final plat = propositions.values.where((p) => (p['portions'] as int) > 0 && texte.contains(p['recette']['nom'] as String)).firstOrNull?['recette']['id'] as String?;
      if (plat == null) {
        generales.add(texte);
      } else {
        parPlat[plat] = (titre: parPlat[plat]?.titre ?? t.semPlatBloque, details: [...?parPlat[plat]?.details, texte], plat: plat);
      }
    }
    return [...parPlat.values, if (generales.isNotEmpty) (titre: t.semACorrigerTitre, details: generales, plat: null)];
  }
}
