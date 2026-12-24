import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/bande.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';

// « Encore 10 articles » : ce qui reste, ce que ça coûte, et les deux façons de lire la liste.
class EnteteCourses extends StatelessWidget {
  const EnteteCourses({super.key, required this.restants, required this.panier, required this.total, required this.vue, required this.onVue, required this.onAjouter, required this.onPartager});

  final int restants, panier;
  final num total;
  final String vue;
  final ValueChanged<String> onVue;
  final VoidCallback onAjouter, onPartager;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 6, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Semantics(
                    container: true,
                    header: true,
                    identifier: 'courses-titre',
                    child: Text(restants == 0 ? t.couToutAchete : t.couTitre(restants), textScaler: echelleTitre(context), style: theme.textTheme.displaySmall),
                  ),
                ),
              ),
              Semantics(identifier: 'courses-ajout', child: IconButton(tooltip: t.couAjouterListe, iconSize: 28, icon: const Icon(LucideIcons.plus), onPressed: onAjouter)),
              Semantics(identifier: 'courses-partager', child: IconButton(tooltip: t.couPartager, icon: const Icon(LucideIcons.share), onPressed: onPartager)),
            ],
          ),
          const SizedBox(height: 6),
          // les coches partent du compte : TalkBack l'annonce quand il change
          if (restants > 0) Semantics(liveRegion: true, child: Text(t.couResume(euros(total), panier, panier + restants), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600))),
          // les deux semaines validées : la liste de la suivante, pour faire les courses en avance
          if (s.deuxListes)
            ChoixMots<String>(
              [
                for (final (id, cle) in [(s.semaine, 'courses-semaine-active'), (s.prochaine, 'courses-semaine-suivante')]) (valeur: id, texte: semaineDu(id, s.debutDe(id)), id: cle, lu: null),
              ],
              choisis: {s.semaineCourses},
              onChoisir: s.voirCourses,
            ),
          // la vue choisie est mémorisée ; cocher un article dans l'une le coche dans l'autre, même état serveur
          ChoixMots<String>(
            [(valeur: 'rayon', texte: t.couParRayon, id: 'vue-rayon', lu: null), (valeur: 'recette', texte: t.couParRecette, id: 'vue-recette', lu: null)],
            choisis: {vue},
            onChoisir: onVue,
          ),
        ],
      ),
    );
  }
}

// Un produit emballé peut contenir des traces des allergies du foyer : elles se disent une fois en haut, chaque produit porte une mention courte.
class BandeAllergies extends StatelessWidget {
  const BandeAllergies(this.codes, {super.key});

  final Set<String> codes;

  // « arachides (Lina) » : le nom de l'allergène, et chez qui
  String _qui(AppState s, String code) {
    final noms = [
      for (final m in s.membres)
        if (List<String>.from(m['profil']?['allergenes'] ?? const []).contains(code)) m['nom'] as String,
    ];
    final nom = s.referentiel.allergene(code);
    return noms.isEmpty ? nom : '$nom (${noms.join(', ')})';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final (fond, texte) = BandeEncre.couleurs(context);
    return Bande(
      couleur: fond,
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.couAllergiesTitre(codes.map((c) => _qui(s, c)).join(', ')), style: theme.textTheme.titleMedium?.copyWith(color: texte)),
            Text(t.couAllergiesTexte, style: theme.textTheme.bodyMedium?.copyWith(color: texte, height: 1.25)),
          ],
        ),
      ),
    );
  }
}
