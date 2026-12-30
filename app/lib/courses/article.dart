import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'achats.dart';
import 'conservation.dart';
import 'ligne.dart';

typedef EtatArticle = ({bool coche, String? par, bool horsLigne, String? diff, String? peremption});

// La liste lue pour ce téléphone : ce que dit le serveur, et par-dessus les coches qui attendent d'être envoyées.
class ListeCourses {
  ListeCourses({required this.week, required this.enAttente, required this.horsLigne, required this.moi});

  final Json week;
  final Map<String, Json> enAttente;
  final bool horsLigne;
  final String? moi;

  late final Json _rapport = week['rapport'] as Json;
  late final List<Json> _placard = List<Json>.from(_rapport['placard'] ?? const []);
  late final List<Json> ajouts = List<Json>.from(week['ajouts'] ?? const []);
  late final Map<String, Json> _cochees = {for (final c in List<Json>.from(week['cochees'] ?? const [])) c['nom'] as String: c};

  // une coche en attente sans « acheter » ne touche pas au placard
  bool _acheter(Json p) => (enAttente[p['nom']]?['acheter'] ?? p['acheter']) == true;

  // un article de placard à acheter devient une ligne cochable normale, mêlée aux courses
  late final List<Json> articles = [
    for (final c in List<Json>.from(_rapport['courses'] ?? const [])) _aRacheter(c),
    for (final p in _placard)
      if (_acheter(p)) _aRacheter({...p, 'placard': true}),
  ];

  // acheté en partie : la ligne montre ce qui manque et son prix ; cochée, elle compte pour le total (achat)
  Json _aRacheter(Json c) => switch (_cochees[c['nom']]) {
    {'manque': final String manque, 'manque_cout': final num cout} when !enAttente.containsKey(c['nom']) => {...c, 'manque': manque, 'cout': cout},
    _ => c,
  };
  late final List<Json> placardChezNous = [for (final p in _placard) if (!_acheter(p)) p];

  EtatArticle etat(Json c) {
    final nom = c['nom'] as String;
    final local = enAttente[nom], serveur = _cochees[nom];
    final peremption = local?['peremption'] as String? ?? serveur?['peremption'] as String?;
    if (local != null) return (coche: local['coche'] == true, par: moi, horsLigne: horsLigne, diff: null, peremption: peremption);
    if (serveur == null) return (coche: false, par: null, horsLigne: false, diff: null, peremption: peremption);
    // a_jour: false — l'achat a changé depuis le cochage, calculé par le serveur
    if (serveur['a_jour'] == false) return (coche: false, par: null, horsLigne: false, diff: c['manque'] == null ? traduction.couDiffChange : traduction.couDejaAchete(achatDe(c), sansEquivalent(serveur['achat'] as String)), peremption: peremption);
    return (coche: true, par: serveur['par'] as String?, horsLigne: false, diff: null, peremption: peremption);
  }
}

// Nb d'articles encore à acheter (liste + placard « à acheter » + ajouts perso), pour le nombre de l'onglet Courses ; une coche pas encore envoyée compte.
int articlesRestants(Json? week, Map<String, Json> enAttente) {
  if (week?['rapport'] == null) return 0;
  final liste = ListeCourses(week: week!, enAttente: enAttente, horsLigne: false, moi: null);
  return comptageArticles(liste.articles, (c) => liste.etat(c).coche, liste.ajouts).restant;
}

// Un article du rapport : quantité de rayon (agrégée) par défaut, ou celle d'une seule recette.
class LigneCourse extends StatelessWidget {
  const LigneCourse(this.c, {super.key, required this.etat, this.quantite, required this.moi, required this.onTap, this.hauteur, required this.onRepasser, required this.onNoter});

  final Json c;
  final EtatArticle etat;
  final String? quantite, moi;
  // coché sans réseau : la hauteur d'avant, gardée pour ne pas pousser les suivants ; la date se note depuis le message ou dans le panier
  final double? hauteur;
  // avec la hauteur de la ligne touchée
  final ValueChanged<double> onTap;
  final VoidCallback onRepasser, onNoter;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final nom = c['nom'] as String;
    final ref = AppScope.of(context).referentiel;
    final EtatArticle(:coche, :par, :horsLigne, :diff, :peremption) = etat;
    final enPlace = hauteur != null;
    final ligne = LigneArticle(
      nom: nom,
      coche: coche,
      onTap: () => onTap(context.size!.height),
      quantite: quantite ?? aPrendre(c),
      attente: quantite == null && horsLigne ? t.couHorsLigneSync : null,
      verifier: [for (final a in List<String>.from(c['verifier'] ?? const [])) ref.allergene(a)],
      details: [
        // par recette, l'article n'est pas acheté à ce prix-là (conditionnement, prorata trompeur) : pas de prix par ligne
        if (quantite == null && !horsLigne)
          [
            if (c['surplus'] == true && c['manque'] == null) t.couIlEnFaut((c['besoin'] as String).replaceAll(RegExp(r' \(.*\)'), '')),
            if (c['cout'] case final num prix) euros(prix),
          ].join(', '),
        ?diff,
        if (par != null && par != moi && !enPlace) t.couCochePar(par),
        if (!coche && !seGarde(c)) quandAcheter(c),
      ],
      dessous: [
        if (c['placard'] == true && !coche) LienSouligne(t.couJenAiDeja, key: ValueKey('deja-${repere(nom)}'), id: 'deja-${repere(nom)}', onTap: onRepasser),
        // cochée sur place, la ligne n'invite pas à noter une date, mais montre celle qu'on vient de noter
        if (coche && perissable(c) && (!enPlace || peremption != null)) PeremptionLigne(c: c, peremption: peremption, onNoter: onNoter),
      ],
    );
    return enPlace ? ConstrainedBox(constraints: BoxConstraints(minHeight: hauteur!), child: ligne) : ligne;
  }
}

// Un article ajouté à la main : pris, il ne se supprime plus.
class LigneAjout extends StatelessWidget {
  const LigneAjout(this.a, {super.key, required this.onCocher, required this.onSupprimer});

  final Json a;
  final VoidCallback onCocher, onSupprimer;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final nom = a['nom'] as String;
    final coche = a['coche'] == true;
    return LigneArticle(
      nom: nom,
      coche: coche,
      onTap: onCocher,
      attente: a['attente'] == true ? t.couHorsLigneSync : null,
      details: [if (!coche && a['par'] != null) t.couAjoutePar(a['par'] as String)],
      tete: coche ? null : IconButton(tooltip: t.couSupprimerNom(nom), icon: const Icon(LucideIcons.x), onPressed: onSupprimer),
    );
  }
}
