import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/cocotte.dart';
import '../core/langue.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';

// Le premier écran, sans foyer : cinq cocottes, la promesse, et les deux façons d'entrer sous le pouce.
class Accueil extends StatelessWidget {
  const Accueil({super.key, required this.onCreer, required this.onRejoindre});

  final VoidCallback onCreer, onRejoindre;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final style = theme.textTheme.displayLarge!.copyWith(color: theme.colorScheme.onSurface);
    final echelle = echelleTitre(context);
    return Scaffold(
      backgroundColor: Teinte.ciel.de(context),
      body: LayoutBuilder(
        builder: (context, c) {
          // les cocottes prennent ce que le titre laisse ; ce qui explique l'app se lit en dessous, en faisant défiler
          final titre = TextPainter(text: TextSpan(text: t.onbTitre, style: style), textDirection: TextDirection.ltr, textScaler: echelle)..layout(maxWidth: c.maxWidth - 40);
          final hauteurTitre = titre.height;
          titre.dispose();
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              SizedBox(height: max(220, c.maxHeight - hauteurTitre - 12), child: const _Cocottes()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Semantics(header: true, child: Text(t.onbTitre, style: style, textScaler: echelle)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Text(t.onbSousTitre, style: theme.textTheme.titleMedium),
                    Text(t.onbCommentCaMarche, style: theme.textTheme.bodyLarge),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      // épinglés : les cocottes ne repoussent jamais les actions hors de l'écran
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(identifier: 'accueil-creer', child: FilledButton(onPressed: onCreer, child: Text(t.onbCreerFoyer, textAlign: TextAlign.center))),
              const SizedBox(height: 4),
              Semantics(
                identifier: 'accueil-rejoindre',
                child: TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(64, 52), textStyle: theme.textTheme.titleLarge),
                  onPressed: onRejoindre,
                  child: Text(t.onbRejoindreFoyer, textAlign: TextAlign.center),
                ),
              ),
              const Center(child: LienLangue()),
            ],
          ),
        ),
      ),
    );
  }
}

// Une grande cocotte au milieu, quatre qui débordent des bords ; les cotes sont celles de la maquette, 360 × 452.
class _Cocottes extends StatelessWidget {
  const _Cocottes();

  static const _tajine = ['chicken-leg-raw', 'chickpeas', 'carrot', 'yellow-onion'];
  static const _patate = ['sweet-potato', 'brown-lentils', 'spinach', 'red-onion'];
  static const _dinde = ['white-rice-bowl', 'chicken-breast-raw', 'carrot'];
  static const _dahl = ['tomato', 'spinach', 'yellow-onion', 'ginger-root'];
  static const _chili = ['dark-red-kidney-beans-canned', 'red-bell-pepper', 'tomato', 'thai-red-chili'];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final k = c.maxHeight / 452;
      Widget pot(Email email, List<String> icones, double largeur, double angle) =>
          Cocotte(email: email, largeur: largeur * k, angle: angle, contenu: IngredientsDessines(icones));
      return ClipRect(
        child: Stack(
          children: [
            Positioned(left: -92 * k, top: 40 * k, child: pot(Email.sapin, _tajine, 236, 30)),
            Positioned(right: -74 * k, top: 38 * k, child: pot(Email.prune, _patate, 230, -40)),
            Positioned(left: -92 * k, top: 272 * k, child: pot(Email.rose, _dinde, 214, -35)),
            Positioned(right: -88 * k, top: 256 * k, child: pot(Email.framboise, _dahl, 226, 24)),
            Positioned(left: (c.maxWidth - 324 * k) / 2, top: 118 * k, child: pot(Email.cobalt, _chili, 324, -14)),
          ],
        ),
      );
    },
  );
}
