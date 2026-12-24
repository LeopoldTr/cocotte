import 'dart:math';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/cocotte.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'bandes.dart';

// Un plat à choisir : sa cocotte, son nom, ses portions. Choisi, son fond se colore ; le toucher ouvre sa feuille.
class TuilePlat extends StatelessWidget {
  const TuilePlat(this.r, {super.key, required this.teinte, required this.portions, required this.pas, required this.alertes, this.aimee = false, this.soir, required this.onOuvrir, required this.onPortions});

  final Json r;
  final Teinte teinte;
  final int portions;
  // le pas du foyer pour −/+ et pour l'ajout (2 × pas)
  final int pas;
  // ce qui ne convient pas à quelqu'un du foyer, ou un soir mal choisi : dit avant l'ajout, sans l'empêcher
  final List<String> alertes;
  // aimée par quelqu'un du foyer, et recalée par personne
  final bool aimee;
  // « mardi soir » : cuisiné ce soir-là plutôt qu'à la session
  final String? soir;
  final VoidCallback onOuvrir;
  final ValueChanged<int> onPortions;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final nom = r['nom'] as String;
    final choisie = portions > 0;
    return Material(
      color: choisie ? teinte.de(context) : theme.colorScheme.surface,
      child: Column(
        children: [
          Expanded(
            child: Semantics(
              key: ValueKey('plat-${r['id']}'),
              identifier: 'plat-${repere(nom)}',
              button: true,
              selected: choisie,
              child: InkWell(
                onTap: onOuvrir,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 14, 10, 4),
                  child: Column(
                    children: [
                      SizedBox(width: double.infinity, child: Center(child: CocotteRecette(r['id'] as String, largeur: 144, angle: (r['id'] as String).codeUnits.last.isEven ? -18 : 20))),
                      const SizedBox(height: 6),
                      Text(nom, textAlign: TextAlign.center, style: theme.textTheme.titleMedium?.copyWith(height: 1.15)),
                      if (aimee) Padding(padding: const EdgeInsets.only(top: 4), child: _Centree(LucideIcons.heart, t.semDejaAime)),
                      if (soir != null) Padding(padding: const EdgeInsets.only(top: 4), child: _Centree(LucideIcons.moon, soir!)),
                      for (final a in alertes) Padding(padding: const EdgeInsets.only(top: 4), child: LigneIcone(LucideIcons.circleAlert, a)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 52,
            child: choisie
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(tooltip: t.semRetirerPortions(nom), icon: const Icon(LucideIcons.minus), onPressed: () => onPortions(max(0, portions - pas))),
                      // le changement s'annonce avec les totaux (choisir) : pas de région live en plus
                      Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(portionsDe(portions), style: theme.textTheme.titleLarge?.copyWith(fontSize: 18)))),
                      IconButton(tooltip: t.semAjouterPortions(nom), icon: const Icon(LucideIcons.plus), onPressed: portions < 40 ? () => onPortions(min(40, portions + pas)) : null),
                    ],
                  )
                : Semantics(
                    key: ValueKey('ajouter-${r['id']}'),
                    identifier: 'ajouter-${repere(nom)}',
                    child: TextButton.icon(
                      style: TextButton.styleFrom(minimumSize: const Size(120, 48), textStyle: theme.textTheme.titleLarge?.copyWith(fontSize: 18)),
                      icon: const Icon(LucideIcons.plus, size: 24),
                      label: FittedBox(fit: BoxFit.scaleDown, child: Text(t.semAjouter, semanticsLabel: t.semAjouterNom(nom, portionsDe(2 * pas)))),
                      onPressed: () => onPortions(2 * pas),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// Une précision courte sous un nom centré
class _Centree extends StatelessWidget {
  const _Centree(this.icone, this.texte);

  final IconData icone;
  final String texte;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    spacing: 5,
    children: [
      Icon(icone, size: 15, applyTextScaling: true),
      Flexible(child: Text(texte, style: Theme.of(context).textTheme.titleSmall?.copyWith(height: 1.15))),
    ],
  );
}

// Deux plats par ligne, d'un bord à l'autre ; un seul en grand texte. Deux voisins n'ont jamais le même fond.
class GrillePlats extends StatelessWidget {
  const GrillePlats(this.recettes, this.tuile, {super.key});

  final List<Json> recettes;
  final Widget Function(Json r, Teinte teinte) tuile;

  @override
  Widget build(BuildContext context) {
    final colonnes = texteAgrandi(context) ? 1 : 2;
    final teintes = teintesVoisines([for (final r in recettes) r['id'] as String], colonnes: colonnes);
    return Column(
      children: [
        for (var i = 0; i < recettes.length; i += colonnes)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var j = i; j < i + colonnes; j++) Expanded(child: j < recettes.length ? tuile(recettes[j], teintes[j]) : const SizedBox()),
              ],
            ),
          ),
      ],
    );
  }
}
