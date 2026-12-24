import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'couleurs.dart';

export 'couleurs.dart';

// Un rayon par rôle, aucun rayon local (garde « arrondi » de scripts/gardes.ts) : moyen pour un bouton ou un champ, grand pour une feuille.
abstract final class Arrondi {
  static const petit = BorderRadius.all(Radius.circular(8));
  static const moyen = BorderRadius.all(Radius.circular(18));
  static const grand = BorderRadius.all(Radius.circular(24));
}

const _titres = 'BagelFatOne';

// le texte d'une étape en cuisine, lu à 50 cm : un corps de texte agrandi, défini ici une fois
TextStyle styleEtape(TextTheme t) => t.bodyLarge!.copyWith(fontSize: 25, height: 30 / 25, fontWeight: FontWeight.w700);

// Les grands titres grandissent moins vite que le texte, comme le fait Android 14 : à 200 % un mot de 45 sp sortirait de l'écran.
TextScaler echelleTitre(BuildContext context) => MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);

// un mot long (« champignons »), ou deux liés par une insécable, rétrécit le titre au lieu de se couper au milieu
TextStyle styleTitre(BuildContext context, String titre, TextStyle style, double largeur) {
  var plusLong = 0.0;
  for (final mot in titre.split(' ')) {
    final p = TextPainter(text: TextSpan(text: mot, style: style), textDirection: TextDirection.ltr, textScaler: echelleTitre(context))..layout();
    plusLong = max(plusLong, p.width);
    p.dispose();
  }
  return plusLong <= largeur ? style : style.copyWith(fontSize: style.fontSize! * largeur / plusLong * .98);
}

// Bagel Fat One pour les titres, les doses et les boutons ; une seule graisse. Figtree pour tout ce qui se lit.
TextTheme _textes(TextTheme base) {
  TextStyle titre(double taille, double ligne) => TextStyle(fontFamily: _titres, fontSize: taille, height: ligne, fontWeight: FontWeight.w400, letterSpacing: -.01 * taille);
  TextStyle texte(double taille, double ligne, FontWeight graisse) => TextStyle(fontFamily: 'Figtree', fontSize: taille, height: ligne, fontWeight: graisse, letterSpacing: 0);
  return base.merge(
    TextTheme(
      displayLarge: titre(45, .95),
      displayMedium: titre(40, .95),
      displaySmall: titre(35, .97),
      headlineLarge: titre(30, 1),
      headlineMedium: titre(27, 1),
      headlineSmall: titre(25, 1.05),
      titleLarge: titre(21, 1.1),
      titleMedium: texte(17, 1.25, FontWeight.w700),
      titleSmall: texte(15, 1.25, FontWeight.w700),
      bodyLarge: texte(16, 1.35, FontWeight.w500),
      bodyMedium: texte(15, 1.35, FontWeight.w500),
      bodySmall: texte(13, 1.3, FontWeight.w500),
      labelLarge: texte(15, 1.25, FontWeight.w700),
      labelMedium: texte(13, 1.25, FontWeight.w600),
      labelSmall: texte(12, 1.25, FontWeight.w600),
    ),
  );
}

ThemeData theme(Brightness b) {
  final c = couleurs(b);
  final base = ThemeData(colorScheme: c, useMaterial3: true, fontFamily: 'Figtree');
  final textes = _textes(base.textTheme);
  // les tailles M3 ne sont fusionnées qu'au Theme.of : les styles passés aux composants les prennent ici
  final t = Typography.englishLike2021.merge(textes);
  const arrondi = RoundedRectangleBorder(borderRadius: Arrondi.moyen);
  final petitBouton = t.titleLarge?.copyWith(fontSize: 16);
  return base.copyWith(
    scaffoldBackgroundColor: c.surface,
    textTheme: textes,
    appBarTheme: AppBarThemeData(backgroundColor: c.surface, surfaceTintColor: Colors.transparent, scrolledUnderElevation: 0, titleTextStyle: t.headlineSmall?.copyWith(color: c.onSurface)),
    cardTheme: CardThemeData(color: c.surfaceContainerLow, elevation: 0, shape: arrondi),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: arrondi, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10), minimumSize: const Size(64, 56), textStyle: t.titleLarge),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(shape: arrondi, minimumSize: const Size(64, 52), textStyle: petitBouton, foregroundColor: c.onSurface, side: BorderSide(color: c.onSurface, width: 2)),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: arrondi, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), textStyle: petitBouton, foregroundColor: c.onSurface)),
    checkboxTheme: CheckboxThemeData(
      shape: const CircleBorder(),
      side: WidgetStateBorderSide.resolveWith((s) => s.contains(WidgetState.selected) ? BorderSide.none : BorderSide(color: c.onSurface, width: 2.5)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.primary,
      linearTrackColor: c.surfaceContainerHighest,
      linearMinHeight: 6,
      borderRadius: BorderRadius.zero,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.surfaceContainerHigh,
      side: BorderSide.none,
      shape: const RoundedRectangleBorder(borderRadius: Arrondi.petit),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: c.surfaceContainerHighest,
      contentPadding: const EdgeInsets.all(16),
      border: const OutlineInputBorder(borderRadius: Arrondi.moyen, borderSide: BorderSide.none),
    ),
  );
}
