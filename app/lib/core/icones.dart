
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'cocotte.dart';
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
      child: Center(child: Cocotte.fermee(email: Email.framboise, largeur: size * .8)),
    );
    // décoratif : le nom est écrit à côté
    return icone == null ? empty : DessinIngredient(icone, taille: size, repli: empty);
  }
}

// Les cuisines sont des mots de recette, en français dans les données ; les filtres et les fiches les disent dans la langue de l'app.
// Une cuisine ajoutée par un foyer reste comme il l'a écrite.
String nomCuisine(Object? cuisine) => (langue == 'en' ? _enAnglais['$cuisine'.toLowerCase()] : null) ?? '$cuisine';

const _enAnglais = {
  'levantine': 'Levantine',
  'turque': 'Turkish',
  'grecque': 'Greek',
  'marocaine': 'Moroccan',
  'persane': 'Persian',
  'géorgienne': 'Georgian',
  'indienne': 'Indian',
  'thaïlandaise': 'Thai',
  'vietnamienne': 'Vietnamese',
  'coréenne': 'Korean',
  'japonaise': 'Japanese',
  'mexicaine': 'Mexican',
  'américaine': 'American',
  'italienne': 'Italian',
  'espagnole': 'Spanish',
  'française': 'French',
};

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
      message: nomCuisine(cuisine),
      child: Text(d, style: TextStyle(fontSize: size)),
    );
  }
}
