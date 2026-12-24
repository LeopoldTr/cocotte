import 'package:material_ui/material_ui.dart';

import 'dessins.dart';

export 'dessins.dart' show Onglet;

// La barre du bas : pleine largeur, sans pastille ; l'onglet ouvert a son dessin plein et son nom en gras.
class BarreOnglets extends StatelessWidget {
  const BarreOnglets({super.key, required this.actif, required this.noms, required this.onChoisir, this.restants = 0});

  final Onglet actif;
  final Map<Onglet, String> noms;
  final ValueChanged<Onglet> onChoisir;
  // les articles qui restent à acheter, écrits à côté du cabas
  final int restants;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Color teinte(Set<WidgetState> s) => s.contains(WidgetState.selected) ? scheme.onSurface : scheme.onSurfaceVariant;
    return NavigationBarTheme(
      data: NavigationBarThemeData(
        height: 68,
        backgroundColor: scheme.surfaceContainer,
        elevation: 0,
        indicatorColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: teinte(s), size: 28)),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => theme.textTheme.labelMedium?.copyWith(color: teinte(s), fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600),
        ),
      ),
      child: NavigationBar(
        selectedIndex: actif.index,
        onDestinationSelected: (i) => onChoisir(Onglet.values[i]),
        destinations: [
          for (final o in Onglet.values)
            Semantics(
              key: ValueKey('onglet-${o.name}'),
              identifier: 'onglet-${o.name}',
              child: NavigationDestination(icon: _icone(o, false), selectedIcon: _icone(o, true), label: noms[o]!),
            ),
        ],
      ),
    );
  }

  Widget _icone(Onglet o, bool plein) => Builder(
    builder: (context) {
      final dessin = CustomPaint(
        size: const Size.square(28),
        painter: DessinOnglet(o, plein, IconTheme.of(context).color!, Theme.of(context).colorScheme.surfaceContainer),
      );
      if (o != Onglet.courses || restants == 0) return dessin;
      final style = Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w800, height: 1, color: Theme.of(context).colorScheme.onSurface);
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
