import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/cocotte.dart';
import '../core/api.dart';
import '../core/icones.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../semaine/bandes.dart' show LigneIcone;
import 'allergies.dart';
import 'avis_foyer.dart';
import 'doses.dart';
import 'filtres.dart';

// Toutes les recettes du foyer, cherchées par nom, aimées en premier : partagé par la feuille de choix et l'onglet Recettes.
List<Json> recettesFiltrees(List<Json> recettes, String recherche) {
  final q = fold(recherche.trim());
  return recettes.where((r) => q.isEmpty || fold(r['nom'] as String).contains(q)).toList()
    ..sort((a, b) => (aimeeDuFoyer(b) ? 1 : 0) - (aimeeDuFoyer(a) ? 1 : 0));
}

// Une recette de la bibliothèque : nom (❤ si aimée du foyer), cuisine et prix, match du foyer ; `trailing` dit l'état côté appelant.
class RecetteTile extends StatelessWidget {
  const RecetteTile(this.r, {super.key, this.trailing, required this.onTap});

  final Json r;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    key: ValueKey('bibliotheque-${repere(r['nom'])}'),
    identifier: 'bibliotheque-${repere(r['nom'])}',
    child: ListTile(
    leading: CocotteRecette(r['id'] as String, largeur: 72),
    title: Text.rich(
      TextSpan(
        children: [
          // espace insécable : l'icône reste collée au dernier mot, jamais seule à la ligne
          TextSpan(text: aimeeDuFoyer(r) ? '${r['nom']} ' : r['nom'] as String),
          if (aimeeDuFoyer(r))
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Icon(LucideIcons.heart, size: 16, color: Theme.of(context).colorScheme.primary, semanticLabel: context.t.recAimeeParLeFoyer),
            ),
        ],
      ),
    ),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            children: [
              WidgetSpan(alignment: PlaceholderAlignment.middle, child: Drapeau(r['cuisine'], size: 14)),
              TextSpan(text: ' ${context.t.recMetaListe(nomCuisine(r['cuisine']), duree(dureeRecette(r)), euros(r['cout_portion'] as num))}'),
            ],
          ),
        ),
        // avant le choix : la même mention que dans l'onglet Recettes
        for (final m in mentionsAllergie(AppScope.of(context), r)) Padding(padding: const EdgeInsets.only(top: 4), child: Mention(m)),
        for (final x in aEviter(r)) Padding(padding: const EdgeInsets.only(top: 4), child: LigneIcone(LucideIcons.circleAlert, x)),
        if (r['avis_foyer'] != null) Padding(padding: const EdgeInsets.only(top: 4), child: BadgeFoyer(r)),
      ],
    ),
    trailing: trailing,
    onTap: onTap,
  ),
  );
}
