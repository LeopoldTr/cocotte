import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/cocotte.dart';
import '../core/icones.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../semaine/bandes.dart' show texteAgrandi;
import '../semaine/semaine_page.dart';
import 'allergies.dart';
import 'bande_recette.dart';
import 'filtres.dart';

// Une recette de Découvrir en pleine page : son fond, une cocotte plus large que l'écran, celle d'avant refermée qui dépasse à gauche.
// Les barres du haut et du bas flottent dessus : le Scaffold donne leur hauteur dans MediaQuery.padding.
class PageDeck extends StatelessWidget {
  const PageDeck(this.r, {super.key, this.precedente, this.accueil = false});

  final Json r;
  final String? precedente;
  final bool accueil;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final t = context.t;
    final id = r['id'] as String;
    final marges = MediaQuery.paddingOf(context);
    final description = r['description'] as String? ?? '';
    final aime = r['avis_foyer'] == 'a_convaincre' ? quiAime(r) : null;
    final fait = theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600);
    final mentions = mentionsAllergie(s, r);
    return Semantics(
      button: true,
      label: r['nom'] as String,
      child: Material(
      color: couleursDe(id).fond.de(context),
      child: InkWell(
        onTap: () => ouvrirRecette(context, id),
        child: Padding(
          padding: EdgeInsets.only(top: marges.top, bottom: marges.bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (accueil) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 4), child: Text(t.recDisCeQuiTente, style: theme.textTheme.bodyLarge)),
              Expanded(
                child: LayoutBuilder(
                  builder: (_, c) {
                    final largeur = math.min(c.maxWidth * 1.14, c.maxHeight * 270 / 220);
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        if (precedente != null) Positioned(left: -largeur * .4, top: 0, child: CocotteRecette(precedente!, largeur: largeur * .8, fermee: true, angle: 30)),
                        // décalée vers la droite quand elle déborde : l'anse sort de l'écran
                        Positioned(right: math.min((c.maxWidth - largeur) / 2, -12), top: (c.maxHeight - Cocotte.hauteur(largeur)) / 2, child: CocotteRecette(id, largeur: largeur, angle: -24)),
                      ],
                    );
                  },
                ),
              ),
              Flexible(
                flex: 0,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .42),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        ExcludeSemantics(child: Text(r['nom'] as String, textScaler: echelleTitre(context), style: theme.textTheme.displayMedium?.copyWith(fontSize: 36))),
                        Text(t.recMetaDecouvrir(duree(dureeRecette(r)), euros(r['cout_portion'] as num), nomCuisine(r['cuisine'])), style: theme.textTheme.titleMedium),
                        for (final m in mentions) Mention(m),
                        for (final a in allergiesDuFoyer(s, r))
                          if (a.presents.isEmpty) Text(constatAllergie(a), style: fait),
                        for (final x in aEviter(r)) Text(x, style: fait),
                        if (aime != null) Text(aime, style: fait),
                        if (description.isNotEmpty) Text(description, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyLarge),
                      ],
                    ),
                  ),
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

// Les réponses sous le pouce : annuler, passer, cette semaine, et le grand « J'aime ».
class ReponsesDeck extends StatelessWidget {
  const ReponsesDeck({super.key, required this.onAnnuler, required this.onReponse, required this.semaine});

  final VoidCallback? onAnnuler;
  final void Function(String) onReponse;
  final bool semaine;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Material(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // une colonne par réponse : une légende longue passe à la ligne au lieu de déborder
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // toujours là, effacé tant qu'il n'y a rien à reprendre
                  Expanded(child: _Reponse(t.annuler, const Icon(LucideIcons.undo2, size: 28), 'decouvrir-annuler', onAnnuler)),
                  Expanded(child: _Reponse(t.recPasser, const Icon(LucideIcons.x, size: 28), 'decouvrir-passer', () => onReponse('passe'))),
                  if (semaine) Expanded(child: _Reponse(t.recCetteSemaine, const Icon(LucideIcons.cookingPot, size: 28), 'decouvrir-semaine', () => onReponse('semaine'))),
                ],
              ),
              Semantics(
                identifier: 'decouvrir-aime',
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: Size(64, texteAgrandi(context) ? 56 : 60)),
                  icon: const Icon(LucideIcons.heart, size: 26),
                  label: Text(t.recJaime),
                  onPressed: () => onReponse('aime'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Reponse extends StatelessWidget {
  const _Reponse(this.texte, this.icone, this.identifiant, this.onTap);

  final String texte, identifiant;
  final Widget icone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    identifier: identifiant,
    button: true,
    enabled: onTap != null,
    child: InkWell(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? .4 : 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 4,
            children: [icone, Text(texte, textAlign: TextAlign.center, textScaler: echelleTitre(context), style: Theme.of(context).textTheme.titleSmall?.copyWith(height: 1.05))],
          ),
        ),
      ),
    ),
  );
}
