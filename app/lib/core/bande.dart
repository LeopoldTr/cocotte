import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

// Une bande de couleur d'un bord à l'autre de l'écran : la brique des listes, à la place des cartes.
class Bande extends StatelessWidget {
  const Bande({super.key, required this.couleur, required this.child, this.marge = const EdgeInsets.fromLTRB(20, 12, 20, 12)});

  final Color couleur;
  final Widget child;
  final EdgeInsets marge;

  @override
  Widget build(BuildContext context) => ColoredBox(color: couleur, child: Padding(padding: marge, child: child));
}

// Une seule action à mener, sur fond d'encre : cuisiner, valider. Le bouton passe sous le texte quand la place manque.
class BandeAction extends StatelessWidget {
  const BandeAction({super.key, required this.titre, required this.detail, required this.bouton, required this.onPressed, required this.identifiant});

  final String titre, detail, bouton, identifiant;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (fond, texte) = BandeEncre.couleurs(context);
    return Bande(
      couleur: fond,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titre, style: theme.textTheme.titleLarge?.copyWith(color: texte)),
              Text(detail, style: theme.textTheme.bodyMedium?.copyWith(color: texte)),
            ],
          ),
          Semantics(
            identifier: identifiant,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: BandeEncre.bouton, foregroundColor: encre),
              onPressed: onPressed,
              child: Text(bouton),
            ),
          ),
        ],
      ),
    );
  }
}

// Un mot long (« champignons »), ou deux liés par une insécable, rétrécit le titre au lieu de se couper au milieu.
TextStyle styleAjuste(BuildContext context, String titre, TextStyle style, double largeur) {
  var plusLong = 0.0;
  for (final mot in titre.split(' ')) {
    final p = TextPainter(text: TextSpan(text: mot, style: style), textDirection: TextDirection.ltr, textScaler: echelleTitre(context))..layout();
    plusLong = max(plusLong, p.width);
    p.dispose();
  }
  return plusLong <= largeur ? style : style.copyWith(fontSize: style.fontSize! * largeur / plusLong * .98);
}
