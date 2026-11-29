import 'package:material_ui/material_ui.dart';

import '../core/state.dart';
import '../core/weeks.dart';

// Les deux semaines validées : la liste de la suivante, pour faire les courses en avance
class ChoixListe extends StatelessWidget {
  const ChoixListe({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (!s.deuxListes) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, right: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final (id, cle) in [(s.semaine, 'courses-semaine-active'), (s.prochaine, 'courses-semaine-suivante')])
            Semantics(
              identifier: cle,
              selected: s.semaineCourses == id,
              child: ChoiceChip(label: Text(semaineDu(id, s.debutDe(id))), selected: s.semaineCourses == id, onSelected: (_) => s.voirCourses(id)),
            ),
        ],
      ),
    );
  }
}
