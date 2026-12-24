import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/cocotte.dart';
import '../core/api.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../recettes/avis_foyer.dart';
import '../recettes/recette_widgets.dart';
import 'idees.dart';
import 'semaine_page.dart';

class CarteRecette extends StatelessWidget {
  const CarteRecette(this.r, {super.key, required this.portions, required this.pas, required this.alertes, required this.bloque, required this.onPortions, this.onRemplacer, this.cuisson});

  final Json r;
  final int portions;
  // le pas du foyer pour −/+ et pour l'ajout (2 × pas)
  final int pas;
  // ce qui ne convient pas à quelqu'un du foyer, d'après les profils du moment
  final List<String> alertes;
  // choisie, elle empêche de valider
  final bool bloque;
  final void Function(int) onPortions;
  // choisie côté serveur : 2 ou 3 recettes qui tiennent à sa place (semaine proposée)
  final VoidCallback? onRemplacer;
  // choisie : quand elle est cuisinée (JourCuisson)
  final Widget? cuisson;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final choisie = portions > 0;
    final details = [r['cuisine'], if (r['cout_portion'] != null) t.semParPortion(euros(r['cout_portion'] as num))].join(' · ');
    // les avis du foyer vivent sur la recette de la bibliothèque, pas sur celle de la semaine
    final aimee = s.recette(r['id']);
    final e = r['etiquettes'] as Json?;
    final jours = r['frigo_jours'] as int?;
    // ce qui départage deux idées sans ouvrir leur fiche
    final etiquettes = [
      if (e?['vegetalien'] == true)
        Etiquette(t.semVegan, icone: Picto.vegetal, petite: true)
      else if (e?['vegetarien'] == true)
        Etiquette(t.semVege, icone: Picto.vegetal, petite: true),
      if (e?['piquant'] == true) Etiquette(t.semPiquant, icone: Picto.piment, petite: true),
      if (r['co2_niveau'] == 'faible') Etiquette(t.semCo2Faible, petite: true),
      if (r['co2_niveau'] == 'eleve') Etiquette(t.semCo2Eleve, petite: true),
      if ((r['hors_saison'] as List?)?.isNotEmpty == true) Etiquette(t.semHorsSaison, petite: true),
      if (jours != null)
        Etiquette(jours == 0 ? t.semMangerLeJourMeme : t.semFrigoJours(jours), icone: Picto.frigo, lu: jours == 0 ? null : t.semJoursAuFrigo(jours), petite: true),
      for (final a in List<String>.from(e?['allergenes'] ?? const [])) Etiquette(s.referentiel.allergene(a), lu: t.semContient(s.referentiel.allergene(a)), petite: true),
    ];
    return Card(
      color: choisie ? scheme.secondaryContainer : null,
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        selected: choisie,
        onTapHint: choisie ? null : t.semChoisirPortions(portionsDe(2 * pas)),
        child: InkWell(
          // une carte choisie ne se retire qu'avec « − » : un toucher de trop ne perd pas les portions réglées
          onTap: choisie ? null : () => onPortions(2 * pas),
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, 12, 4, choisie ? 0 : 12),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      // 84 dp : la cible de 48 dp au coin de l'image reste dans le Stack, donc touchable en entier
                      child: SizedBox.square(
                        dimension: 84,
                        child: Stack(
                          children: [
                            CocotteRecette(r['id'] as String, largeur: 88),
                            // l'icône change de forme, pas seulement la couleur de la carte ; choisie, elle retire d'un geste
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Builder(
                                builder: (context) {
                                  final pastille = SizedBox.square(
                                    dimension: 48,
                                    child: Center(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(color: scheme.surface, shape: BoxShape.circle),
                                        child: Icon(choisie ? LucideIcons.circleCheck : LucideIcons.circlePlus, color: scheme.primary, size: 28),
                                      ),
                                    ),
                                  );
                                  if (!choisie) return pastille;
                                  return Tooltip(
                                    message: t.semRetirerSelection(r['nom']),
                                    child: InkWell(
                                      customBorder: const CircleBorder(),
                                      onTap: () => retirerAvecAnnuler(context, r['nom'] as String, portions, onPortions),
                                      child: pastille,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(r['nom'], style: theme.textTheme.titleMedium),
                          if ((r['description'] as String? ?? '').isNotEmpty)
                            Text(r['description'], maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                          Text(details, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                          if (aimee?['avis_foyer'] != null)
                            Padding(padding: const EdgeInsets.only(top: 6), child: Align(alignment: Alignment.centerLeft, child: BadgeFoyer(aimee!))),
                          if (etiquettes.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Wrap(spacing: 6, runSpacing: 4, children: etiquettes)),
                          for (final a in alertes) Padding(padding: const EdgeInsets.only(top: 8), child: Alerte(a)),
                          if (bloque)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Alerte(t.semValiderGrise, icone: LucideIcons.ban),
                            ),
                        ],
                      ),
                    ),
                    // un seul bouton 48×48 pour les deux actions secondaires : deux icônes côte à côte ne tenaient pas sur un petit écran
                    PopupMenuButton<VoidCallback>(
                      tooltip: t.semVoirOuEcarter,
                      icon: const Icon(LucideIcons.ellipsisVertical),
                      onSelected: (action) => action(),
                      itemBuilder: (_) => [
                        if (s.recette(r['id']) != null)
                          PopupMenuItem(
                            value: () => ouvrirRecette(context, r['id'], portions: portions, onPortions: onPortions, pas: pas),
                            child: Text(t.semVoirRecette),
                          ),
                        PopupMenuItem(value: () => pasPourNous(context, r), child: Text(t.semPasPourNous)),
                      ],
                    ),
                  ],
                ),
                if (choisie)
                  Row(
                    children: [
                      const SizedBox(width: 88),
                      Expanded(child: Text(t.semPortionsTitre)),
                      IconButton(tooltip: t.semRetirerPortions(r['nom']), icon: const Icon(LucideIcons.minus), onPressed: () => onPortions(max(0, portions - pas))),
                      // le changement s'annonce avec les totaux (choisir) : pas de région live en plus
                      Semantics(
                        label: portionsDe(portions),
                        excludeSemantics: true,

                        child: Text('$portions', style: theme.textTheme.titleMedium),
                      ),
                      IconButton(
                        tooltip: t.semAjouterPortions(r['nom']),
                        icon: const Icon(LucideIcons.plus),
                        onPressed: portions < 40 ? () => onPortions(min(40, portions + pas)) : null,
                      ),
                    ],
                  ),
                // remplacer et le soir de cuisson sur une ligne, tant qu'elle tient
                if (choisie && (onRemplacer != null || cuisson != null))
                  Padding(
                    padding: const EdgeInsets.only(left: 76),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (onRemplacer != null)
                            Semantics(
                              key: ValueKey('remplacer-${r['id']}'),
                              identifier: 'remplacer-${repere(r['nom'])}',
                              child: TextButton.icon(
                                icon: const Icon(LucideIcons.arrowLeftRight),
                                label: Text(t.semRemplacer, semanticsLabel: t.semRemplacerNom(r['nom'])),
                                onPressed: onRemplacer,
                              ),
                            ),
                          ?cuisson,
                        ],
                      ),
                    ),
                  ),
                if (choisie && r['cout_portion'] != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 88, right: 12, bottom: 8),
                    child: Text(
                      t.semTotalConditionnements,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
