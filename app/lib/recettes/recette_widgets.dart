import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/weeks.dart';
import '../core/icones.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../cuisine/gestes.dart';
import '../l10n/l10n.dart';
import 'doses.dart';

// Un fait sur la recette (régime, conservation, allergène) : pas une action, donc pas une puce Material.
class Etiquette extends StatelessWidget {
  const Etiquette(this.texte, {super.key, this.icone, this.lu, this.petite = false});

  final String texte;
  final Picto? icone;
  // ce que lit TalkBack quand le texte seul ne suffit pas (« frigo 3 j »)
  final String? lu;
  // sous le nom d'une carte d'idée, sans lui faire concurrence
  final bool petite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: scheme.surfaceContainerHigh,
        shape: const RoundedRectangleBorder(borderRadius: Arrondi.petit),
      ),
      child: Padding(
        padding: petite ? const EdgeInsets.symmetric(horizontal: 8, vertical: 2) : const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icone != null) ...[PictoImage(icone!, taille: petite ? 14 : 16), SizedBox(width: petite ? 4 : 6)],
            Flexible(
              child: Text(texte, semanticsLabel: lu, style: (petite ? theme.textTheme.labelMedium : theme.textTheme.labelLarge)?.copyWith(color: scheme.onSurface)),
            ),
          ],
        ),
      ),
    );
  }
}

class Portions extends StatelessWidget {
  const Portions(this.p, {super.key, required this.onChanged});

  final int p;
  final void Function(int) onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.t;
    return DecoratedBox(
      decoration: ShapeDecoration(color: theme.colorScheme.surfaceContainerHigh, shape: const StadiumBorder()),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            identifier: 'portions-moins',
            child: IconButton(tooltip: t.recMoinsPortions, icon: const Icon(LucideIcons.minus), onPressed: p > 1 ? () => onChanged(p - 1) : null),
          ),
          // le texte reste court pour tenir en largeur étroite ; l'infobulle et TalkBack disent que ce compteur sert à afficher, pas à choisir
          Flexible(
            child: Tooltip(
              message: t.recAfficherPour(portionsDe(p)),
              child: Semantics(
                label: t.recAfficherPour(portionsDe(p)),
                liveRegion: true,
                excludeSemantics: true,
                child: Text(portionsDe(p), style: theme.textTheme.titleSmall),
              ),
            ),
          ),
          Semantics(
            identifier: 'portions-plus',
            child: IconButton(tooltip: t.recPlusPortions, icon: const Icon(LucideIcons.plus), onPressed: p < 40 ? () => onChanged(p + 1) : null),
          ),
        ],
      ),
    );
  }
}

// Collée en bas de la fiche ouverte depuis la sélection : mêmes appels que la carte, pour rester synchronisée avec elle.
class BarreSelection extends StatelessWidget {
  const BarreSelection({super.key, required this.nom, required this.portions, required this.pas, required this.onPortions});

  final String nom;
  final int portions;
  final int pas;
  final void Function(int) onPortions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.t;
    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  t.recDansMaSemaine(portionsDe(portions)),
                  style: theme.textTheme.titleSmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(tooltip: t.recRetirerPortions(nom), icon: const Icon(LucideIcons.minus), onPressed: () => onPortions(max(0, portions - pas))),
              Semantics(
                identifier: 'selection-ajouter',
                child: IconButton(
                  tooltip: t.recAjouterPortions(nom),
                  icon: const Icon(LucideIcons.plus),
                  onPressed: portions < 40 ? () => onPortions(portions + pas) : null,
                ),
              ),
              // icône plutôt que texte : un bouton de plus tenait large à côté des deux −/+ sur un petit écran
              Semantics(
                identifier: 'selection-retirer',
                child: IconButton(tooltip: t.recRetirerRecette(nom), icon: const Icon(LucideIcons.trash2), onPressed: () => onPortions(0)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Pastille numérotée reliée à l'étape suivante, durée sous le texte.
class EtapeVue extends StatelessWidget {
  const EtapeVue(this.numero, this.e, {super.key, required this.facteur, required this.derniere});

  final int numero;
  final Json e;
  final num facteur;
  final bool derniere;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: scheme.primaryContainer,
                child: Text('$numero', style: theme.textTheme.labelLarge?.copyWith(color: scheme.onPrimaryContainer)),
              ),
              if (!derniere) Expanded(child: VerticalDivider(width: 2, thickness: 2, color: scheme.outlineVariant)),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 4, bottom: derniere ? 0 : 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(children: spansEtape(e, facteur, const TextStyle(fontWeight: FontWeight.w800))),
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(LucideIcons.timer, size: 16, color: scheme.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text(context.t.recMinutesInsecable(e['min'] as num), style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Une carte repliable (fond teinté + icône) : Jour J, allergènes, rangement, mémo s'en inspirent toutes.
// Un long texte se replie sur 3 lignes quand `ouvert` vaut false, on touche pour tout lire.
class Encart extends StatelessWidget {
  const Encart(this.icone, this.titre, this.texte, {super.key, required this.fond, required this.encre, this.ouvert, this.basculer});

  final Picto icone;
  final String titre;
  final String texte;
  final Color fond;
  final Color encre;
  final bool? ouvert;
  final VoidCallback? basculer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.filled(
      margin: EdgeInsets.zero,
      color: fond,
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: basculer != null,
        expanded: ouvert,
        child: InkWell(
          onTap: basculer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PictoImage(icone),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(titre, style: theme.textTheme.titleSmall?.copyWith(color: encre)),
                      const SizedBox(height: 4),
                      Text(
                        texte,
                        maxLines: ouvert == false ? 3 : null,
                        overflow: ouvert == false ? TextOverflow.ellipsis : null,
                        style: theme.textTheme.bodyMedium?.copyWith(color: encre),
                      ),
                    ],
                  ),
                ),
                if (ouvert != null) Icon(ouvert! ? LucideIcons.chevronUp : LucideIcons.chevronDown, color: encre),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Un ingrédient à sa quantité pour les portions affichées : la fiche recette et la mise en place en cuisine
class LigneIngredient extends StatelessWidget {
  const LigneIngredient(this.l, {super.key, required this.facteur, this.note});

  final Json l;
  final num facteur;
  // en cuisine : ce qu'il faut laisser aux autres recettes quand l'article est partagé
  final String? note;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            CircleAvatar(radius: 20, backgroundColor: theme.colorScheme.surfaceContainerHigh, child: FoodIcon(l['nom'], size: 28)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l['nom'], style: theme.textTheme.bodyLarge),
                  if (note != null) Text(note!, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              [
                quantite(l, facteur: facteur, gParCs: s.articles[l['nom']]?['g_par_cs']),
                if (l['unite'] == 'piece') if (s.articles[l['nom']]?['poids_piece'] case final num g) '× ${nombreCourt(g)} g',
              ].join(' '),
              style: theme.textTheme.titleMedium,
            ),
          ],
        ),
      ),
    );
  }
}
