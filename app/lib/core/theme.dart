import 'package:material_ui/material_ui.dart';

// Direction « Marché » : vert herbe pour la marque, safran pour l'état coché ou en cours, fond crème.
const _herbe = Color(0xFF1F4D3A);
const _safran = Color(0xFFF2B33D);
const _encre = Color(0xFF17201B);

// Rayons de la direction « Marché » : un par rôle, aucun rayon local (garde « arrondi » de scripts/gardes.ts).
abstract final class Arrondi {
  static const petit = BorderRadius.all(Radius.circular(8));
  static const moyen = BorderRadius.all(Radius.circular(16));
  static const grand = BorderRadius.all(Radius.circular(24));
}

// masque alpha (noir = opaque) : une illustration se fond dans le fond par le bas, clair comme sombre
const fonduBas = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [.55, .85], colors: [Colors.black, Colors.transparent]);

// le texte d'une étape en cuisine, lu à 50 cm : un corps de texte agrandi, défini ici une fois
TextStyle styleEtape(TextTheme t) => t.bodyLarge!.copyWith(fontSize: 24, height: 32 / 24, fontWeight: FontWeight.w500);

ColorScheme _couleurs(Brightness b) {
  final base = ColorScheme.fromSeed(seedColor: _herbe, brightness: b, dynamicSchemeVariant: DynamicSchemeVariant.fidelity);
  if (b == Brightness.dark) return base.copyWith(tertiaryContainer: _safran, onTertiaryContainer: _encre);
  return base.copyWith(
    primary: _herbe,
    onPrimary: Colors.white,
    primaryContainer: const Color(0xFFE3EDE4),
    onPrimaryContainer: _herbe,
    secondaryContainer: const Color(0xFFE3EDE4),
    onSecondaryContainer: _herbe,
    tertiary: const Color(0xFF7A5600),
    tertiaryContainer: _safran,
    onTertiaryContainer: _encre,
    surface: const Color(0xFFFBF8F2),
    onSurface: _encre,
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: const Color(0xFFFFFDF8),
    surfaceContainer: const Color(0xFFF1F4EE),
    surfaceContainerHigh: const Color(0xFFEAF0E8),
    surfaceContainerHighest: const Color(0xFFE3EDE4),
  );
}

TextTheme _textes(TextTheme t) => t
    .copyWith(
      displayLarge: t.displayLarge?.copyWith(fontWeight: FontWeight.w800),
      displayMedium: t.displayMedium?.copyWith(fontWeight: FontWeight.w800),
      displaySmall: t.displaySmall?.copyWith(fontWeight: FontWeight.w800),
      headlineLarge: t.headlineLarge?.copyWith(fontWeight: FontWeight.w800),
      headlineMedium: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
      headlineSmall: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
      titleLarge: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      titleMedium: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      titleSmall: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      labelLarge: t.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      labelMedium: t.labelMedium?.copyWith(fontWeight: FontWeight.w600),
    )
    .apply(fontFamily: 'Nunito');

ThemeData theme(Brightness b) {
  final c = _couleurs(b);
  final base = ThemeData(colorScheme: c, useMaterial3: true, fontFamily: 'Nunito');
  const arrondi = RoundedRectangleBorder(borderRadius: Arrondi.moyen);
  const bouton = ButtonStyle(shape: WidgetStatePropertyAll(arrondi));
  // les tailles M3 ne sont fusionnées qu'au Theme.of : les styles passés aux composants les prennent ici
  final t = Typography.englishLike2021.merge(_textes(base.textTheme));
  return base.copyWith(
    scaffoldBackgroundColor: c.surface,
    textTheme: _textes(base.textTheme),
    appBarTheme: AppBarThemeData(backgroundColor: c.surface, surfaceTintColor: Colors.transparent, titleTextStyle: t.headlineSmall?.copyWith(color: c.onSurface)),
    cardTheme: CardThemeData(
      color: c.surfaceContainerLow,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: Arrondi.grand, side: BorderSide(color: c.outlineVariant.withValues(alpha: 0.5))),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: arrondi, minimumSize: const Size(64, 52), textStyle: t.titleMedium),
    ),
    outlinedButtonTheme: const OutlinedButtonThemeData(style: bouton),
    textButtonTheme: const TextButtonThemeData(style: bouton),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surfaceContainer,
      // hauteur de la barre M3 Expressive, que material_ui ne livre pas encore
      height: 64,
      // assez marquée pour dire l'onglet actif sans éteindre le picto gouache
      indicatorColor: c.primary.withValues(alpha: .18),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? c.onPrimary : c.onSurfaceVariant)),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => t.labelMedium?.copyWith(
          color: s.contains(WidgetState.selected) ? c.primary : c.onSurfaceVariant,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(6))),
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.tertiaryContainer : null),
      checkColor: WidgetStatePropertyAll(c.onTertiaryContainer),
      side: WidgetStateBorderSide.resolveWith((s) => s.contains(WidgetState.selected) ? BorderSide.none : BorderSide(color: c.onSurfaceVariant, width: 2)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.tertiaryContainer,
      linearTrackColor: c.surfaceContainerHighest,
      linearMinHeight: 8,
      borderRadius: const BorderRadius.all(Radius.circular(4)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.surfaceContainerHigh,
      side: BorderSide.none,
      shape: const StadiumBorder(),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: c.surfaceContainerHighest,
      // en pilule comme la barre de navigation : 28 dp, la moitié d'un champ d'une ligne
      border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(28)), borderSide: BorderSide.none),
    ),
  );
}
