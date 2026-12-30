
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/ecran_vide.dart';
import '../core/home.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../recettes/recette_detail.dart';
import 'absences.dart';
import 'attente.dart';
import 'choix.dart';
import 'validee.dart';

// Avant validation : on choisit des recettes et leurs portions, les totaux suivent. Après : ce qu'il y a au frigo et au congélateur.
class SemainePage extends StatefulWidget {
  const SemainePage({super.key, required this.onValide, this.retour});

  final VoidCallback onValide;
  // prévient Home qu'une modification est en cours, pour que le retour Android l'annule au lieu de fermer l'app
  final RetourSemaine? retour;

  @override
  State<SemainePage> createState() => _SemainePageState();
}

class _SemainePageState extends State<SemainePage> {
  // la semaine dont la sélection est en cours de modification
  String? modifier;

  // chaque −/+ est déjà enregistré : annuler remet les portions du menu validé
  Future<void> _annuler(Json week) async {
    final s = AppScope.of(context);
    // un plat retiré après avoir été mangé reste au menu pour ses repas passés : il ne revient pas dans la sélection
    final plats = {for (final p in List<Json>.from(week['menu']['plats'])) if (p['retire'] != true) p['id']: p};
    for (final p in List<Json>.from(week['propositions'])) {
      final id = p['recette']['id'];
      final portions = plats[id]?['portions'] as int? ?? 0;
      // un plat retiré du menu garde le jour de sa proposition ; le menu compte en jours du plan, la proposition en jours de la semaine
      final soir = plats[id]?['jour_cuisson'] as int?;
      final jour = plats.containsKey(id) ? (soir == null ? null : dateDuJour(week, soir).weekday) : p['jour'] as int?;
      if (p['portions'] != portions || p['jour'] != jour) await s.choisir(week['semaine'] as String, id, portions, jour: jour);
    }
    if (mounted) _quitterModification();
  }

  void _entrerModification(Json week) {
    setState(() => modifier = week['semaine'] as String);
    // la semaine telle qu'elle est au retour, pas à l'entrée : c'est l'écart avec le menu qu'on défait
    widget.retour?.value = () => run(context, () => _annuler(AppScope.of(context).semaineDe(modifier!)!));
  }

  void _quitterModification() {
    setState(() => modifier = null);
    widget.retour?.value = null;
  }

  @override
  void dispose() {
    widget.retour?.value = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = AppScope.of(context);
    // ‹ › : une semaine passée se lit seule, sans sélection ni validation
    if (!s.modifiable) {
      final vue = s.semaineVue;
      if (vue == null) {
        return s.chargementVue
            ? const SemaineEnAttente()
            : Padding(
                padding: const EdgeInsets.all(16),
                child: EmptyCard(
                  t.semSemaineIntrouvable,
                  action: Semantics(identifier: 'revenir-semaine', child: TextButton(onPressed: () => changerDeSemaine(context, s.revenir), child: Text(t.semRevenir))),
                ),
              );
      }
      if (s.composable(vue)) {
        return EcranVide(
          titre: t.semRienEncore,
          texte: t.semComposerTexte,
          fond: Teinte.lavande,
          action: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(identifier: 'composer-semaine', child: FilledButton(onPressed: () => s.composer(vue['semaine'] as String), child: Text(t.semComposer))),
              Semantics(identifier: 'revenir-semaine', child: TextButton(onPressed: () => changerDeSemaine(context, s.revenir), child: Text(t.semPreparerSuivante))),
            ],
          ),
        );
      }
      if (vue['menu'] == null) {
        return EcranVide(
          titre: t.semAucuneSemaine,
          texte: t.semRienCuisine,
          fond: Teinte.lavande,
          fermee: true,
          action: Semantics(identifier: 'revenir-semaine', child: FilledButton(onPressed: () => changerDeSemaine(context, s.revenir), child: Text(t.semRevenir))),
        );
      }
      return Validee(vue, lecture: true, onRevenir: () => changerDeSemaine(context, s.revenir));
    }
    final week = s.semaineDe(s.affichee);
    if (week == null) {
      return s.loading || s.chargementVue
          ? const SemaineEnAttente()
          : Padding(
              padding: const EdgeInsets.all(16),
              child: EmptyCard(
                t.semSemaineErreur,
                action: TextButton(onPressed: s.refresh, child: Text(t.semReessayer)),
              ),
            );
    }
    if (week['menu'] != null && modifier != week['semaine']) return Validee(week, key: ValueKey(week['semaine']), onModifier: () => _entrerModification(week));
    // personne ne mange ici de la semaine : rien à proposer
    if (week['menu'] == null && week['objectif'] == 0) return const SemaineSansPersonne();
    // pendant une relecture, la semaine active peut encore changer : on ne remplit pas celle qui va partir
    if (s.loading && (week['propositions'] as List).isEmpty && !s.proposees.contains(week['semaine'])) return const SemaineEnAttente();
    // une clé par semaine : passer de l'active à la suivante ne garde pas les portions en cours de l'autre
    return Choix(
      week,
      key: ValueKey(week['semaine']),
      onAnnuler: week['menu'] == null ? null : () => run(context, () => _annuler(week)),
      onValide: _quitterModification,
      onCourses: widget.onValide,
    );
  }
}

// « 2 portions », pas « 2.0 » ; les demi-portions d'un enfant restent visibles
// les prénoms d'un service, dans l'ordre du foyer
String noms(BuildContext context, List<String> ids) {
  final s = AppScope.of(context);
  return ids.map((id) => s.membre(id)?['nom'] ?? id).join(', ');
}

// « maison » / « emporter » / null pour ce membre à ce créneau (grille des 14 demi-journées du lundi au dimanche, cf. foyer/profil_champs.dart)
// weekday : le vrai jour de la semaine (DateTime.weekday), pas le jour du plan
String? grille(Json membre, int weekday, String moment) {
  final repas = List<String?>.from(membre['profil']?['repas'] ?? const []);
  final i = (weekday - 1) * 2 + (moment == 'midi' ? 0 : 1);
  return i < repas.length ? repas[i] : null;
}

void ouvrirRecette(BuildContext context, String id, {num? portions, void Function(int)? onPortions, int pas = 2}) {
  final s = AppScope.of(context);
  final prevu = portions != null && portions > 0 ? portions.round() : null;
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => AppScope(
        state: s,
        child: RecetteDetail(id, prevu: prevu, onPortions: onPortions, pas: pas),
      ),
    ),
  );
}
