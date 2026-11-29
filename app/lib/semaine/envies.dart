import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../l10n/l10n.dart';

// Les envies d'un toucher (week['envies'], dans l'ordre de la saison) : la semaine se recompose avec les recettes les mieux rangées dessus, sans LLM.
class PucesEnvie extends StatelessWidget {
  const PucesEnvie({super.key, required this.envies, required this.choisie, required this.onEnvie, required this.actif});

  final List<Json> envies;
  final String? choisie;
  final ValueChanged<String> onEnvie;
  final bool actif;

  @override
  Widget build(BuildContext context) {
    if (envies.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Text(context.t.semEnvieDeQuoi, style: Theme.of(context).textTheme.labelLarge),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 8,
              children: [
                for (final e in envies)
                  Semantics(
                    key: ValueKey('envie-${e['id']}'),
                    identifier: 'envie-${e['id']}',
                    child: ChoiceChip(
                      label: Text(e['libelle'] as String),
                      selected: choisie == e['id'],
                      onSelected: actif ? (_) => onEnvie(e['id'] as String) : null,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
