import 'package:material_ui/material_ui.dart';

import 'cocotte.dart';
import 'theme.dart';

// Ce qu'on verse à une étape : « 450 g », « lentilles corail », et le dessin de l'ingrédient s'il existe (AppState.icones).
typedef Dose = ({String quantite, String nom, String? icone});

// Les doses d'une étape, lues à 50 cm : posées dans la cocotte jusqu'à trois, en liste au-delà ou quand le texte est agrandi.
class CocotteDoses extends StatelessWidget {
  const CocotteDoses(this.doses, {super.key, required this.email, required this.largeur});

  final List<Dose> doses;
  final Email email;
  // anses comprises : plus large que l'écran, la cocotte déborde des deux côtés
  final double largeur;

  static const _max = 3;

  @override
  Widget build(BuildContext context) {
    if (doses.length > _max || MediaQuery.textScalerOf(context).scale(20) > 26) return _liste(context);
    // le carré inscrit dans le rond de la cocotte, un peu élargi : une ligne de texte n'en touche pas les coins
    final cote = largeur * 172 / 270;
    return Stack(
      alignment: Alignment.center,
      children: [
        Cocotte(email: email, largeur: largeur, angle: -12),
        SizedBox(
          width: cote * .82,
          height: cote * .84,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(width: cote * .82, child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [for (final d in doses) _ligne(context, d, encre)])),
          ),
        ),
      ],
    );
  }

  Widget _liste(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    child: Column(spacing: 12, children: [for (final d in doses) _ligne(context, d, Theme.of(context).colorScheme.onSurface)]),
  );

  Widget _ligne(BuildContext context, Dose d, Color couleur) {
    final t = Theme.of(context).textTheme;
    final liste = doses.length > _max;
    return MergeSemantics(
      child: Row(
        spacing: 14,
        children: [
          SizedBox.square(dimension: liste ? 56 : 80, child: d.icone == null ? null : DessinIngredient(d.icone!)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(d.quantite, textScaler: echelleTitre(context), style: (liste ? t.headlineLarge : t.displayLarge)?.copyWith(color: couleur)),
                Text(d.nom, style: t.titleMedium?.copyWith(color: couleur, fontSize: 20, height: 1.1)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
