import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'dessins.dart';
import 'theme.dart';

export 'dessins.dart' show Onglet;

// La barre du bas flotte au-dessus de la page, arrondie, à l'encre : l'onglet ouvert a son dessin plein, au vert des boutons, et son nom en clair ; les autres sont au trait.
// La page passe dessous (extendBody) : sa dernière ligne remonte avec sousLaBarre, jamais cachée.
class BarreOnglets extends StatelessWidget {
  const BarreOnglets({super.key, required this.actif, required this.noms, required this.onChoisir, this.restants = 0});

  final Onglet actif;
  final Map<Onglet, String> noms;
  final ValueChanged<Onglet> onChoisir;
  // les articles qui restent à acheter, écrits à côté du cabas
  final int restants;

  // sur une tablette ou un téléphone couché, les onglets restent près les uns des autres
  static const _largeurMax = 440.0;
  static const _marge = 8.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (fond, texte) = BandeEncre.couleurs(context);
    final repos = texte.withValues(alpha: .78);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _largeurMax),
            child: Material(
              color: fond,
              elevation: 6,
              shadowColor: encre,
              // un fil clair la détache d'une bande d'encre
              shape: StadiumBorder(side: BorderSide(color: texte.withValues(alpha: .22))),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: _marge),
                child: NavigationBarTheme(
                  data: NavigationBarThemeData(
                    height: 68,
                    backgroundColor: Colors.transparent,
                    elevation: 0,
                    indicatorColor: Colors.transparent,
                    overlayColor: WidgetStatePropertyAll(texte.withValues(alpha: .12)),
                    iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? BandeEncre.bouton : repos, size: 28)),
                    labelTextStyle: WidgetStateProperty.resolveWith(
                      (s) => s.contains(WidgetState.selected)
                          ? theme.textTheme.labelMedium?.copyWith(color: texte, fontWeight: FontWeight.w800)
                          : theme.textTheme.labelMedium?.copyWith(color: repos, fontWeight: FontWeight.w600),
                    ),
                  ),
                  // la marge du geste système est déjà sous la barre
                  child: MediaQuery(
                    data: MediaQuery.of(context).removePadding(removeBottom: true).copyWith(textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: _echelleMax(context))),
                    child: NavigationBar(
                      selectedIndex: actif.index,
                      onDestinationSelected: (i) => onChoisir(Onglet.values[i]),
                      destinations: [
                        for (final o in Onglet.values)
                          Semantics(
                            key: ValueKey('onglet-${o.name}'),
                            identifier: 'onglet-${o.name}',
                            child: NavigationDestination(icon: _icone(o, false, fond, texte), selectedIcon: _icone(o, true, fond, texte), label: noms[o]!),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Material arrête ces noms à 1,3 ; sur un très petit téléphone, le plus long passerait à la ligne avant
  double _echelleMax(BuildContext context) {
    final place = (min(MediaQuery.sizeOf(context).width - 32, _largeurMax) - 2 * _marge) / noms.length;
    var plusLong = 0.0;
    for (final nom in noms.values) {
      final mesure = TextPainter(text: TextSpan(text: nom, style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w800)), textDirection: TextDirection.ltr)..layout();
      plusLong = max(plusLong, mesure.width);
      mesure.dispose();
    }
    return (place / (plusLong + 1)).clamp(1, 1.3);
  }

  Widget _icone(Onglet o, bool plein, Color fond, Color texte) => Builder(
    builder: (context) {
      final dessin = CustomPaint(size: const Size.square(28), painter: DessinOnglet(o, plein, IconTheme.of(context).color!, fond));
      if (o != Onglet.courses || restants == 0) return dessin;
      final style = Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w800, height: 1, color: texte);
      return Stack(
        clipBehavior: Clip.none,
        children: [
          dessin,
          Positioned(left: 30, top: -2, child: Text('$restants', maxLines: 1, softWrap: false, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3), style: style)),
        ],
      );
    },
  );
}
