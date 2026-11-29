import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/state.dart';
import '../l10n/l10n.dart';
import 'cuisine_page.dart';
import 'gestes.dart';

// L'entrée de la session sur Semaine, tant qu'il reste une étape à faire : la cuisine n'a plus d'onglet, elle s'ouvre en plein écran.
class CarteSession extends StatelessWidget {
  const CarteSession(this.week, {super.key});

  final Json week;

  @override
  Widget build(BuildContext context) {
    final steps = List<Json>.from(week['menu']?['session'] ?? const []);
    final faites = steps.where((e) => e['fait'] == true).length;
    // la cuisine suit la semaine active : pas de carte sur la suivante préparée en avance
    if (steps.isEmpty || faites == steps.length || week['semaine'] != AppScope.of(context).semaine) return const SizedBox();
    final t = context.t;
    final scheme = Theme.of(context).colorScheme;
    final commence = !derouleParet(week);
    final recettes = List.from(week['menu']?['plats'] ?? const []).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        color: scheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          // le bouton sous le texte : à 200 % il garde toute la largeur au lieu de pousser le titre hors de la carte
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.cookingPot, color: scheme.onPrimaryContainer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(commence ? t.cuiSessionEnCours : t.cuiSessionCuisine, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: scheme.onPrimaryContainer)),
                        Text(
                          commence ? t.cuiEtapesFaites(faites, steps.length) : t.cuiRecettesEtapes(recettes, steps.length),
                          style: TextStyle(color: scheme.onPrimaryContainer),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: Semantics(
                  identifier: 'lancer-session',
                  child: FilledButton(onPressed: () => ouvrirCuisine(context), child: Text(commence ? t.cuiReprendre : t.cuiCommencer)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
