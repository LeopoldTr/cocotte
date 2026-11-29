
import 'package:material_ui/material_ui.dart';

import 'pictos.dart';
import 'state.dart';
import 'theme.dart';

class FoodIcon extends StatelessWidget {
  const FoodIcon(this.nom, {super.key, this.size = 32});

  final String nom;
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final icone = s.icones[nom];
    final empty = SizedBox.square(
      dimension: size,
      child: Center(child: PictoImage(Picto.repas, taille: size * .6)),
    );
    if (icone == null) return empty;
    // Les icônes des ingrédients appris après la sortie de l'app sont servies par l'API ; décoratives, le nom est écrit à côté.
    return Image.asset(
      'assets/food-icons/$icone.webp',
      width: size,
      height: size,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) =>
          Image.network('${s.api.base}/icones/$icone.webp', width: size, height: size, excludeFromSemantics: true, errorBuilder: (_, _, _) => empty),

    );
  }
}

const _drapeaux = {
  'levantine': '🇱🇧',
  'turque': '🇹🇷',
  'grecque': '🇬🇷',
  'marocaine': '🇲🇦',
  'persane': '🇮🇷',
  'géorgienne': '🇬🇪',
  'indienne': '🇮🇳',
  'thaïlandaise': '🇹🇭',
  'vietnamienne': '🇻🇳',
  'coréenne': '🇰🇷',
  'japonaise': '🇯🇵',
  'mexicaine': '🇲🇽',
  'américaine': '🇺🇸',
  'italienne': '🇮🇹',
  'espagnole': '🇪🇸',
  'française': '🇫🇷',
};

class Drapeau extends StatelessWidget {
  const Drapeau(this.cuisine, {super.key, this.size = 24});

  final String? cuisine;
  final double size;

  @override
  Widget build(BuildContext context) {
    final d = _drapeaux[cuisine?.toLowerCase()];
    if (d == null) return SizedBox.square(dimension: size);
    return Tooltip(
      message: cuisine!,
      child: Text(d, style: TextStyle(fontSize: size)),
    );
  }
}

// Décorative, générée par l'API au premier affichage : en attendant, un aplat avec un couvert.
class IllustrationRecette extends StatelessWidget {
  const IllustrationRecette(this.id, {super.key, this.largeur = 72, this.ratio = 1});

  final String id;
  final double largeur;
  final double ratio;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final hauteur = largeur / ratio;
    final vide = ColoredBox(
      // un voile plutôt qu'une teinte : visible sur une carte blanche comme sur une carte choisie
      color: scheme.primary.withValues(alpha: .08),
      child: Center(child: PictoImage(Picto.repas, taille: hauteur * .5)),
    );
    return ClipRRect(
      borderRadius: Arrondi.moyen,
      child: SizedBox(
        width: largeur,
        height: hauteur,
        child: Image.network(
          '${s.api.base}/illustrations/$id.webp',
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => vide,
          frameBuilder: (_, image, frame, synchrone) => synchrone || frame != null ? image : vide,
        ),
      ),
    );
  }
}
