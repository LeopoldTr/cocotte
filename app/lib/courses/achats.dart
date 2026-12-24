import '../core/api.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';

// « +1 boîte depuis la modification » : diff naïve entre deux quantités affichées (le nombre en tête, le reste identique au singulier près)
final _qte = RegExp(r'^([\d,]+)\s*(.*)$');

// isole le mot compté (singularisé) du reste de la phrase, pour comparer « 1 pot » et « 2 pots »
(String, String) _decoupe(String reste) {
  final mots = reste.split(' ');
  if (mots.isEmpty || mots.first.isEmpty) return ('', reste);
  final mot = mots.first;
  final singulier = mot.length > 1 && mot.endsWith('s') ? mot.substring(0, mot.length - 1) : mot;
  return (singulier, mots.skip(1).join(' '));
}

String diffAchat(String achat, String cocheAchat) {
  final a = _qte.firstMatch(achat);
  final b = _qte.firstMatch(cocheAchat);
  final na = a == null ? null : double.tryParse(a[1]!.replaceAll(',', '.'));
  final nb = b == null ? null : double.tryParse(b[1]!.replaceAll(',', '.'));
  if (na == null || nb == null) return traduction.couDiffChange;
  final (uniteA, resteA) = _decoupe(a![2]!);
  final (uniteB, resteB) = _decoupe(b![2]!);
  if (uniteA != uniteB || resteA != resteB) return traduction.couDiffChange;
  final diff = na - nb;
  final unite = diff.abs() == 1 ? uniteA : (uniteA.isEmpty ? uniteA : '${uniteA}s');
  return traduction.couDiffDepuis('${diff > 0 ? '+' : ''}${partsTexte(diff)} $unite').trim();
}

// L'achat affiché d'un article, vide pour un article de placard d'une vieille semaine qui n'en avait pas encore un
String achatDe(Json c) => (c['achat'] as String?) ?? '';

// Les lignes qui comptent dans le compteur et le badge : la liste de courses, et le placard marqué « à acheter »
// (devenu une ligne cochable comme les autres, pas seulement une case du placard).
List<Json> articlesACompter(Json? rapport) => [
  ...List<Json>.from(rapport?['courses'] ?? const []),
  ...List<Json>.from(rapport?['placard'] ?? const []).where((p) => p['acheter'] == true),
];

// Panier/restant pour un ensemble d'articles + ajouts perso : seule source de vérité pour le badge (home.dart)
// et le décompte de la liste (courses.dart), avec leur propre notion de « coché » (optimiste ou non).
({int panier, int restant}) comptageArticles(List<Json> articles, bool Function(Json) coche, List<Json> ajouts) {
  final panierArticles = articles.where(coche).length;
  final panierAjouts = ajouts.where((a) => a['coche'] == true).length;
  return (panier: panierArticles + panierAjouts, restant: articles.length - panierArticles + ajouts.length - panierAjouts);
}

// Nb d'articles encore à acheter (liste + placard « à acheter » + ajouts perso), pour le badge de l'onglet Courses.
int articlesRestants(Json? week) {
  final rapport = week?['rapport'] as Json?;
  if (rapport == null) return 0;
  final cochees = {for (final c in List<Json>.from(week?['cochees'] ?? const [])) c['nom'] as String: c};
  // un article coché dont l'achat a changé depuis (a_jour: false) redevient à acheter
  bool coche(Json item) => cochees[item['nom']]?['a_jour'] != false && cochees.containsKey(item['nom']);
  final ajouts = List<Json>.from(week?['ajouts'] ?? const []);
  return comptageArticles(articlesACompter(rapport), coche, ajouts).restant;
}

// Le texte envoyé par « Partager la liste » : ce qui reste à acheter, par rayon
String listeAPartager(List<Json> courses, List<Json> placard, List<Json> ajouts) {
  final rayons = <String, List<String>>{};
  for (final c in courses) {
    rayons.putIfAbsent(c['rayon'] as String, () => []).add('${c['nom']} (${c['achat']})');
  }
  if (placard.isNotEmpty) rayons[traduction.couPlacard] = [for (final p in placard) '${p['nom']} (${p['achat'] ?? p['quantite']})'];
  for (final a in ajouts) {
    rayons.putIfAbsent(a['rayon'] as String? ?? traduction.couPerso, () => []).add(a['nom'] as String);
  }
  return rayons.entries.map((e) => '${e.key}\n${e.value.map((l) => '- $l').join('\n')}').join('\n\n');
}

// PUT ne renvoie que la ligne modifiée ({nom, coche, acheter, achat, par, peremption…}) : on la fusionne dans une copie de la semaine.
Json mergerCoche(Json week, Json reponse) {
  final nom = reponse['nom'] as String;
  final cochees = List<Json>.from(week['cochees'] ?? const []).where((c) => c['nom'] != nom).toList();
  if (reponse['coche'] == true) {
    cochees.add({'nom': nom, 'achat': reponse['achat'], 'par': reponse['par'], 'acheter': reponse['acheter'], 'a_jour': true, 'peremption': reponse['peremption'], 'peremption_courte': reponse['peremption_courte']});
  }
  final rapport = <String, dynamic>{...?week['rapport'] as Json?};
  if (rapport['placard'] != null) {
    rapport['placard'] = [
      for (final p in List<Json>.from(rapport['placard']))
        if (p['nom'] == nom) {...p, 'acheter': reponse['acheter'] ?? p['acheter']} else p,
    ];
  }
  return {...week, 'cochees': cochees, 'rapport': rapport};
}

typedef Groupe = List<({Json c, String? quantite})>;

// Par rayon (quantité agrégée) ou par recette (un article partagé sous chacune, en sa propre quantité). L'ordre des groupes
// vient de la liste complète, pas de ce qui reste affiché : il ne bouge pas à chaque coche. Les rayons suivent [rayons], l'ordre d'un
// parcours de magasin ; un rayon inconnu passe après, dans l'ordre de la liste. Un ajout à la main se range dans son rayon, marqué
// 'ajout' ; sans rayon, ou par recette, il va dans le groupe [sansRayon], en dernier.
Map<String, Groupe> grouper(List<Json> articles, bool Function(Json) affiche, {required bool parRecette, required List<String> rayons, List<Json> ajouts = const [], String sansRayon = ''}) {
  final groupes = <String, Groupe>{};
  for (final c in articles) {
    final cles = parRecette
        ? [for (final r in List<Json>.from(c['recettes'] ?? const [])) (r['recette'] as String, r['quantite'] as String?)]
        : [(c['rayon'] as String, null)];
    for (final (cle, quantite) in cles) {
      final g = groupes.putIfAbsent(cle, () => []);
      if (affiche(c)) g.add((c: c, quantite: quantite));
    }
  }
  for (final a in ajouts) {
    final rayon = parRecette ? null : a['rayon'] as String?;
    groupes.putIfAbsent(rayon ?? sansRayon, () => []).add((c: {...a, 'ajout': true}, quantite: null));
  }
  final cles = groupes.keys.toList();
  int rang(String k) => k == sansRayon ? rayons.length + 1 : (parRecette || !rayons.contains(k) ? rayons.length : rayons.indexOf(k));
  final tries = [...cles]..sort((a, b) => rang(a) != rang(b) ? rang(a) - rang(b) : cles.indexOf(a) - cles.indexOf(b));
  return {for (final k in tries) if (groupes[k]!.isNotEmpty) k: groupes[k]!};
}

// Les rayons à montrer, dans l'ordre du magasin : ceux où il reste à prendre et ceux où tout est déjà pris gardent leur place
List<String> ordreDesGroupes(Iterable<String> aPrendre, Iterable<String> pris, Iterable<String> tous) {
  final montres = {...aPrendre, ...pris};
  return [for (final k in tous) if (montres.contains(k)) k];
}
