import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/cocotte.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';

// Une page entière pendant que la semaine se compose, ou quand elle n'a pas pu l'être : la scène en haut, ce qui se passe et quoi faire dessous.
class _Scene extends StatelessWidget {
  const _Scene({required this.fond, required this.scene, required this.hauteur, required this.titre, required this.texte, this.actions = const []});

  final Teinte fond;
  // dessinée dans [largeur] × hauteur, d'un bord à l'autre
  final Widget Function(double largeur) scene;
  final double Function(double largeur) hauteur;
  final String titre;
  final String? texte;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: fond.de(context),
      child: LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // sur un petit écran la scène rétrécit, jamais coupée en bas : le texte et les boutons gardent leur place
                    Builder(
                      builder: (_) {
                        final l = min(c.maxWidth, c.maxWidth * c.maxHeight * (actions.isEmpty ? .56 : .44) / hauteur(c.maxWidth));
                        return Center(child: SizedBox(width: l, height: hauteur(l), child: scene(l)));
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                      child: Semantics(
                        liveRegion: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 8,
                          children: [
                            Semantics(header: true, child: Text(titre, textScaler: echelleTitre(context), style: theme.textTheme.displayMedium)),
                            if (texte case final texte?) Text(texte, style: theme.textTheme.bodyLarge),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (actions.isNotEmpty) Padding(padding: sousLaBarre(context, const EdgeInsets.fromLTRB(20, 20, 20, 16)), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: actions)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// La semaine proposée (POST /proposer, sans LLM) en cours : les ingrédients tombent dans la cocotte.
class CompositionEnCours extends StatelessWidget {
  const CompositionEnCours({super.key, required this.budget});

  final num budget;

  // (dessin, gauche, haut, côté) dans les 270 de large de la cocotte ; les deux derniers sont encore en l'air
  static const _dessins = [
    ('carrot', 62.0, 48.0, 62.0),
    ('yellow-onion', 132.0, 42.0, 58.0),
    ('spinach', 62.0, 112.0, 60.0),
    ('chickpeas', 140.0, 108.0, 62.0),
    ('tomato', 104.0, 88.0, 58.0),
    ('red-bell-pepper', 26.0, -22.0, 48.0),
    ('sweet-potato', 186.0, -16.0, 52.0),
  ];

  @override
  Widget build(BuildContext context) {
    final fixe = MediaQuery.disableAnimationsOf(context);
    return _Scene(
      fond: Teinte.menthe,
      hauteur: (l) => l * 1.06,
      scene: (l) {
        final pot = l * 1.12, e = pot / 270;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(left: -l * .06, top: l * .1, child: Cocotte(email: Email.framboise, largeur: pot)),
            for (final (i, (icone, x, y, cote)) in _dessins.indexed)
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: Duration(milliseconds: fixe ? 0 : 500 + i * 180),
                curve: Interval(i / (_dessins.length + 1), 1, curve: Curves.easeOutBack),
                builder: (_, v, enfant) => Positioned(left: -l * .06 + x * e, top: l * .1 + y * e - (1 - v) * l * .7, child: Opacity(opacity: v.clamp(0, 1), child: enfant)),
                child: DessinIngredient(icone, taille: cote * e),
              ),
          ],
        );
      },
      titre: context.t.semOnRemplit,
      texte: context.t.semOnRemplitDetail(eurosRond(budget.round())),
    );
  }
}

// Rien ne tient (422), ou le réseau a manqué : pourquoi, et par où continuer.
class CompositionImpossible extends StatelessWidget {
  const CompositionImpossible({super.key, required this.raison, required this.rienNeTient, required this.reglage, required this.onAssistant, required this.onReessayer, required this.onChoisir});

  // null : écrite dans l'autre langue, réessayer la redonne
  final String? raison;
  // le serveur n'a trouvé aucune semaine qui tienne avec les favoris et le catalogue
  final bool rienNeTient;
  // [raison] nomme un réglage du foyer à changer
  final bool reglage;
  final VoidCallback onAssistant, onReessayer, onChoisir;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    return _Scene(
      fond: Teinte.lavande,
      hauteur: (l) => l * .92,
      scene: (l) => Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(left: -l * .24, top: 0, child: Cocotte.fermee(email: Email.cobalt, largeur: l * .72)),
          Positioned(right: -l * .24, top: 0, child: Cocotte.fermee(email: Email.sapin, largeur: l * .68)),
          Positioned(
            left: l * .1,
            top: l * .2,
            child: Cocotte(
              email: Email.framboise,
              largeur: l * .8,
              contenu: ColoredBox(
                color: creme,
                child: Center(child: Text('?', textScaler: TextScaler.noScaling, style: theme.textTheme.displayLarge?.copyWith(fontSize: l * .26, color: encre))),
              ),
            ),
          ),
        ],
      ),
      titre: rienNeTient ? t.semRienNeTient : t.semPasDeSemaine,
      texte: switch (raison) {
        null => null,
        final r when reglage => t.semRienNeTientDetail(majuscule(r)),
        final r => majuscule(r),
      },
      actions: [
        if (rienNeTient)
          Semantics(identifier: 'idees-assistant-vide', child: FilledButton(onPressed: onAssistant, child: Text(t.semDemanderAssistant, textAlign: TextAlign.center)))
        else
          FilledButton(onPressed: onReessayer, child: Text(t.semReessayer)),
        Semantics(
          identifier: 'choisir-moi-meme',
          child: TextButton(style: TextButton.styleFrom(minimumSize: const Size(64, 52), textStyle: theme.textTheme.titleLarge), onPressed: onChoisir, child: Text(t.semChoisirMoiMeme, textAlign: TextAlign.center)),
        ),
      ],
    );
  }
}
