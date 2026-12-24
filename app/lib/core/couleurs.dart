import 'package:material_ui/material_ui.dart';

// Direction « gourmande » : encre aubergine sur beurre, une bande de couleur par jour ou par recette, une cocotte émaillée par plat.
// Le jaune (Limite) ne sert qu'aux dates limites : ni une recette, ni un bouton, ni un état ne le prennent.
const encre = Color(0xFF3A1230);
const _beurre = Color(0xFFFFF4DC);
const _nuit = Color(0xFF240A1E);
const _clair = Color(0xFFFFF1D8);
const _pois = Color(0xFFC6DE5B);

// Les fonds en aplat : une section, un jour, une recette. Le texte posé dessus prend colorScheme.onSurface.
enum Teinte {
  ciel(Color(0xFFA9CBF7), Color(0xFF17345F)),
  pois(_pois, Color(0xFF3D4A10)),
  radis(Color(0xFFFFB3C3), Color(0xFF6B1F3A)),
  lavande(Color(0xFFCDBAF7), Color(0xFF3F2A6B)),
  menthe(Color(0xFF9FE0C4), Color(0xFF124A3A));

  const Teinte(this._jour, this._soir);
  final Color _jour, _soir;

  Color de(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? _soir : _jour;
}

// L'émail d'une cocotte et son bord foncé, les mêmes en clair et en sombre
enum Email {
  framboise(Color(0xFFC4215F), Color(0xFF96134A)),
  cobalt(Color(0xFF2A4FBF), Color(0xFF1C3890)),
  sapin(Color(0xFF17705A), Color(0xFF0D5342)),
  rose(Color(0xFFE2557F), Color(0xFFB93760)),
  prune(Color(0xFF6B3FA0), Color(0xFF4E2A7B));

  const Email(this.couleur, this.bord);
  final Color couleur, bord;
}

// l'intérieur d'une cocotte sans photo et le bouton de son couvercle ; le texte dessus reste à l'encre, même en sombre
const creme = Color(0xFFFFF7E4);
const boutonCouvercle = Color(0xFFFFF1D0);
const reflet = Color(0xFFFFFFFF);
// une assiette : son aile et son creux, les mêmes en clair et en sombre
const porcelaine = Color(0xFFFFFCF4);
const creuxAssiette = Color(0xFFF1E6D2);

// Une date limite (« à finir mercredi soir ») : la seule bande jaune de l'app, la même en clair et en sombre
abstract final class Limite {
  static const fond = Color(0xFFFFBE1A);
  static const texte = encre;
}

// Le congélateur : un bleu de nuit, le même en clair et en sombre
abstract final class Froid {
  static const fond = Color(0xFF17345F);
  static const texte = _clair;
}

// Une bande d'encre : le fond le plus fort de l'app ; sur la nuit, un ton plus clair que l'écran pour s'en détacher
abstract final class BandeEncre {
  static const bouton = _pois;

  static (Color fond, Color texte) couleurs(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return c.brightness == Brightness.dark ? (c.surfaceContainerHighest, c.onSurface) : (encre, _beurre);
  }
}

// masque alpha (noir = opaque) : un contenu s'efface vers le bas, clair comme sombre
const fonduBas = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [.55, .85], colors: [Color(0xFF000000), Colors.transparent]);

// L'identité d'une recette, la même sur tous les écrans et tous les téléphones : son fond et son émail.
typedef CouleursRecette = ({Teinte fond, Email email});

const _couples = <CouleursRecette>[
  (fond: Teinte.ciel, email: Email.framboise),
  (fond: Teinte.pois, email: Email.cobalt),
  (fond: Teinte.radis, email: Email.sapin),
  (fond: Teinte.lavande, email: Email.rose),
  (fond: Teinte.menthe, email: Email.prune),
  (fond: Teinte.ciel, email: Email.sapin),
  (fond: Teinte.lavande, email: Email.cobalt),
];

// String.hashCode change d'une version de Dart à l'autre : une somme pondérée, exacte aussi dans le navigateur
CouleursRecette couleursDe(String id) => _couples[id.codeUnits.fold(7, (h, c) => (h * 31 + c) % 1000003) % _couples.length];

// Les fonds de recettes posées côte à côte (colonnes) ou l'une sous l'autre : deux voisines ne se confondent pas, la seconde prend la teinte suivante ; aucune ne se fond dans la [page] ; l'émail ne change jamais.
List<Teinte> teintesVoisines(List<String> ids, {int colonnes = 1, Teinte? page}) {
  final teintes = <Teinte>[];
  for (final (i, id) in ids.indexed) {
    final prises = {?page, if (i % colonnes > 0) teintes[i - 1], if (i >= colonnes) teintes[i - colonnes]};
    var t = couleursDe(id).fond;
    while (prises.contains(t)) {
      t = Teinte.values[(t.index + 1) % Teinte.values.length];
    }
    teintes.add(t);
  }
  return teintes;
}

ColorScheme couleurs(Brightness b) => b == Brightness.dark
    ? const ColorScheme(
        brightness: Brightness.dark,
        primary: _pois,
        onPrimary: encre,
        primaryContainer: Color(0xFF3D4A10),
        onPrimaryContainer: _clair,
        secondary: Color(0xFF9FE0C4),
        onSecondary: encre,
        secondaryContainer: Color(0xFF124A3A),
        onSecondaryContainer: _clair,
        tertiary: Color(0xFFCDBAF7),
        onTertiary: encre,
        tertiaryContainer: Color(0xFF3F2A6B),
        onTertiaryContainer: _clair,
        error: Color(0xFFFFB3C3),
        onError: encre,
        errorContainer: Color(0xFF6B1F3A),
        onErrorContainer: _clair,
        surface: _nuit,
        onSurface: _clair,
        onSurfaceVariant: Color(0xFFD9BFD0),
        surfaceContainerLowest: Color(0xFF1A0615),
        surfaceContainerLow: Color(0xFF2C0F25),
        surfaceContainer: Color(0xFF33122B),
        surfaceContainerHigh: Color(0xFF3F1A36),
        surfaceContainerHighest: Color(0xFF4A2340),
        outline: Color(0xFFA98A9F),
        outlineVariant: Color(0xFF6A4460),
        inverseSurface: _beurre,
        onInverseSurface: encre,
        inversePrimary: encre,
        surfaceTint: Colors.transparent,
      )
    : const ColorScheme(
        brightness: Brightness.light,
        primary: encre,
        onPrimary: _beurre,
        primaryContainer: _pois,
        onPrimaryContainer: encre,
        secondary: Color(0xFF17705A),
        onSecondary: _beurre,
        secondaryContainer: Color(0xFF9FE0C4),
        onSecondaryContainer: encre,
        tertiary: Color(0xFF4E2A7B),
        onTertiary: _beurre,
        tertiaryContainer: Color(0xFFCDBAF7),
        onTertiaryContainer: encre,
        error: Color(0xFF96134A),
        onError: _beurre,
        errorContainer: Color(0xFFFFB3C3),
        onErrorContainer: encre,
        surface: _beurre,
        onSurface: encre,
        onSurfaceVariant: Color(0xFF6E4A63),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFFFFCF4),
        surfaceContainer: Color(0xFFFFFCF4),
        surfaceContainerHigh: Color(0xFFF9E9C9),
        surfaceContainerHighest: Color(0xFFF4E0BB),
        outline: Color(0xFF8A6A7F),
        outlineVariant: Color(0xFFD9C3B8),
        inverseSurface: encre,
        onInverseSurface: _beurre,
        inversePrimary: _pois,
        surfaceTint: Colors.transparent,
      );
