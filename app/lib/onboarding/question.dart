import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/cocotte.dart';
import '../core/theme.dart';
import '../core/langue.dart';
import '../foyer/changer.dart';
import '../l10n/l10n.dart';

// Une des questions de l'accueil : sa couleur, son rang, la cocotte qui se remplit d'un ingrédient à chaque réponse, et l'action en bas.
// contenu : des bandes pleine largeur ; un Expanded prend la place qui reste sur un grand écran.
class PageEtape extends StatelessWidget {
  const PageEtape({super.key, required this.rang, required this.total, required this.titre, this.intro, required this.fond, required this.onRetour, required this.contenu, required this.action, this.pied});

  final int rang, total;
  final String titre;
  final String? intro;
  // null : le beurre de l'app
  final Teinte? fond;
  final VoidCallback? onRetour;
  final List<Widget> contenu;
  final Widget action;
  final Widget? pied;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: fond?.de(context) ?? theme.colorScheme.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_entete(context, theme), ...contenu]),
                  ),
                ],
              ),
            ),
            ?pied,
            Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 12), child: action),
          ],
        ),
      ),
    );
  }

  Widget _entete(BuildContext context, ThemeData theme) => Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned(
        right: -22,
        top: 4,
        child: Cocotte(email: Email.framboise, largeur: 140, angle: -20, contenu: _Remplie(rang)),
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 124),
            // en grand texte, la langue passe à la ligne
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onRetour == null) const SizedBox(width: 20) else Padding(padding: const EdgeInsets.only(left: 4), child: IconButton(tooltip: context.t.qEtapePrecedente, icon: const Icon(LucideIcons.arrowLeft), onPressed: onRetour)),
                    Flexible(child: Text(context.t.qEtapeSur(rang, total), style: theme.textTheme.titleMedium)),
                    const SizedBox(width: 4),
                    // un foyer à moitié décrit n'empêche pas de revenir aux autres
                    const BoutonFoyers(),
                    const SizedBox(width: 8, height: 48),
                  ],
                ),
                // Foyer, où la langue se choisit, n'est pas encore ouvert
                if (onRetour == null) const Padding(padding: EdgeInsets.only(left: 20), child: LienLangue()),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // une marge, pas une largeur maximale : la hauteur qui reste se calcule sur la vraie largeur du texte
                Container(
                  constraints: const BoxConstraints(minHeight: 78),
                  padding: const EdgeInsets.only(right: 92),
                  child: Semantics(container: true, header: true, child: Text(titre, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15), style: theme.textTheme.displaySmall)),
                ),
                if (intro != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(intro!, style: theme.textTheme.bodyLarge)),
              ],
            ),
          ),
        ],
      ),
    ],
  );
}

class _Remplie extends StatelessWidget {
  const _Remplie(this.reponses);

  final int reponses;

  // (dessin, gauche, haut, côté), dans l'intérieur de 172 du dessin de la cocotte
  static const _ingredients = [
    ('yellow-onion', 14.0, 20.0, 78.0),
    ('carrot', 98.0, 8.0, 84.0),
    ('tomato', 58.0, 56.0, 82.0),
    ('spinach', 4.0, 92.0, 84.0),
    ('chickpeas', 104.0, 82.0, 86.0),
    ('red-bell-pepper', 58.0, 112.0, 80.0),
    ('potato', 116.0, 40.0, 66.0),
    ('parsley', 44.0, 20.0, 70.0),
  ];

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: creme,
    child: FittedBox(
      child: SizedBox.square(
        dimension: 172,
        child: Stack(
          children: [
            for (final (icone, x, y, cote) in _ingredients.take(reponses)) Positioned(left: x, top: y, child: DessinIngredient(icone, taille: cote)),
          ],
        ),
      ),
    ),
  );
}
