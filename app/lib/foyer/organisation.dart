import 'package:material_ui/material_ui.dart';

import '../core/cocotte.dart';
import '../core/crans.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'habitudes.dart';

// La durée de la session dans une grande cocotte, seul ou à deux, et le budget sauf quand la page Foyer le montre déjà : chaque changement s'enregistre.
class Organisation extends StatelessWidget {
  const Organisation({super.key, this.budget = true, this.remplir = false});

  final bool budget;
  // la cocotte prend la hauteur qui reste, dans un parent de hauteur connue
  final bool remplir;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final r = s.reglages;
    final t = context.t;
    final cocotte = ColoredBox(
      color: Teinte.ciel.de(context),
      child: Center(
        child: Crans(
          id: 'duree-session',
          valeur: (r['session_max_min'] as num?)?.round() ?? 240,
          pas: 30,
          min: 30,
          max: 600,
          question: t.orgDureeMax,
          suffixe: t.uniteMin,
          onValide: (n) => s.regler({'session_max_min': n}),
          builder: _duree,
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (remplir) Expanded(child: cocotte) else cocotte,
        ColoredBox(
          color: Theme.of(context).colorScheme.surface,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TitreBande(t.orgSeulOuDeux),
                ChoixMots<int>(
                  [(valeur: 1, texte: t.orgUnCuisinier, id: 'choix-cuisiniers-à-1', lu: null), (valeur: 2, texte: t.orgDeuxCuisiniers, id: 'choix-cuisiniers-à-2', lu: null)],
                  choisis: {(r['cuisiniers'] as num?)?.toInt() ?? 1},
                  onChoisir: (n) => run(context, () => s.regler({'cuisiniers': n})),
                ),
              ],
            ),
          ),
        ),
        if (budget)
          ColoredBox(
            color: Teinte.pois.de(context),
            child: Crans(
              id: 'budget',
              valeur: (r['budget_max'] as num?)?.round() ?? 100,
              pas: 5,
              min: 1,
              max: 1000,
              question: t.foyerBudgetSemaine,
              suffixe: '€',
              onValide: (n) => s.regler({'budget_max': n}),
              builder: _budget,
            ),
          ),
      ],
    );
  }

  static Widget _duree(BuildContext context, CransState c) => SizedBox(
    height: 326,
    width: double.infinity,
    child: Stack(
      alignment: Alignment.center,
      children: [
        // la cocotte sort un peu des deux bords ; son fond crème porte le chiffre, à l'encre même en sombre
        const Positioned(
          top: -6,
          child: Cocotte(email: Email.framboise, largeur: 392, angle: -24),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Text(context.t.orgOnSArrete, textScaler: echelleTitre(context), style: Theme.of(context).textTheme.titleMedium?.copyWith(color: encre)),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                c.moins(context.t.orgMoinsLongtemps, couleur: encre),
                c.valeur(
                  '${context.t.orgOnSArrete} ${duree(c.n)}',
                  SizedBox(
                    width: 134,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(_heures(c.n), textScaler: TextScaler.noScaling, style: Theme.of(context).textTheme.displayLarge?.copyWith(fontSize: 60, color: encre)),
                    ),
                  ),
                ),
                c.plus(context.t.orgPlusLongtemps, couleur: encre),
              ],
            ),
          ],
        ),
      ],
    ),
  );

  // une heure ronde se passe de ses minutes
  static String _heures(int min) => min >= 60 && min % 60 == 0 ? traduction.orgHeures(min ~/ 60) : duree(min);

  static Widget _budget(BuildContext context, CransState c) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 6, 8),
      child: Row(
        children: [
          Expanded(
            child: c.valeur(
              '${eurosRond(c.n)} ${context.t.orgDeCourses}',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(eurosRond(c.n), textScaler: echelleTitre(context), style: theme.textTheme.displaySmall),
                  Text(context.t.orgDeCourses, style: theme.textTheme.bodyLarge),
                ],
              ),
            ),
          ),
          c.moins(context.t.orgMoinsDeBudget),
          c.plus(context.t.orgPlusDeBudget),
        ],
      ),
    );
  }
}
