import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'cocotte.dart';
import 'theme.dart';
import 'ui.dart';

// Un écran sans contenu (rien à acheter, rien à cuisiner, une erreur) : une grande cocotte en haut, ce qui se passe, et une seule chose à faire.
class EcranVide extends StatelessWidget {
  const EcranVide({super.key, required this.titre, required this.texte, this.fond = Teinte.radis, this.email = Email.sapin, this.contenu, this.fermee = false, this.action});

  final String titre, texte;
  final Teinte fond;
  final Email email;
  // ce qu'on voit dans la cocotte ; absent, elle est vide
  final Widget? contenu;
  // couvercle posé : c'est fini
  final bool fermee;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: fond.de(context),
      child: LayoutBuilder(
        builder: (context, c) {
          // la cocotte prend le haut de l'écran sans en chasser le texte
          final pot = min(c.maxWidth * 1.14, c.maxHeight * .5 * 270 / 220);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: action == null ? sousLaBarre(context, const EdgeInsets.only(bottom: 16)) : const EdgeInsets.only(bottom: 16),
                  children: [
                    SizedBox(
                      height: Cocotte.hauteur(pot) + 14,
                      child: OverflowBox(
                        minWidth: 0,
                        minHeight: 0,
                        maxWidth: double.infinity,
                        maxHeight: double.infinity,
                        alignment: Alignment.topCenter,
                        child: fermee
                            ? Cocotte.fermee(email: email, largeur: pot, angle: -24)
                            : Cocotte(email: email, largeur: pot, angle: -24, contenu: contenu == null ? null : ColoredBox(color: creme, child: contenu)),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 10,
                        children: [
                          Semantics(header: true, child: Text(titre, textScaler: echelleTitre(context), style: theme.textTheme.displaySmall)),
                          if (texte.isNotEmpty) Text(texte, style: theme.textTheme.bodyLarge),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (action != null) Padding(padding: sousLaBarre(context, const EdgeInsets.fromLTRB(20, 8, 20, 12)), child: action),
            ],
          );
        },
      ),
    );
  }
}

// Rien n'a jamais pu être lu : ce n'est pas une page vide
class EcranNonCharge extends StatelessWidget {
  const EcranNonCharge(this.titre, {super.key, required this.onReessayer});

  final String titre;
  final VoidCallback onReessayer;

  @override
  Widget build(BuildContext context) =>
      EcranVide(titre: titre, texte: context.t.verifieConnexion, fond: Teinte.ciel, email: Email.framboise, action: FilledButton(onPressed: onReessayer, child: Text(context.t.semReessayer)));
}
