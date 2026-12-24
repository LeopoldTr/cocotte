import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/bande.dart';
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
    final commence = !derouleParet(week);
    final recettes = List.from(week['menu']?['plats'] ?? const []).length;
    return BandeAction(
      titre: commence ? t.cuiSessionEnCours : t.cuiSessionCuisine,
      detail: commence ? t.cuiEtapesFaites(faites, steps.length) : t.cuiRecettesEtapes(recettes, steps.length),
      bouton: commence ? t.cuiReprendre : t.cuiCommencer,
      identifiant: 'lancer-session',
      onPressed: () => ouvrirCuisine(context),
    );
  }
}
