import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/bande.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../courses/depense.dart';
import '../cuisine/carte_session.dart';
import '../cuisine/cuisine_page.dart';
import '../l10n/l10n.dart';
import 'absences.dart';
import 'bande_aujourdhui.dart';
import 'bandes.dart';
import 'congelateur_page.dart';
import 'noter.dart';
import 'repas_du_jour.dart';

// Après validation : toute la semaine en bandes, d'un coup d'œil. Le passé sous couvercle, aujourd'hui en grand, la date limite en jaune ; un jour s'ouvre d'un toucher.
class Validee extends StatelessWidget {
  const Validee(this.week, {super.key, this.onModifier, this.lecture = false, this.onRevenir});

  final Json week;
  // absent (navigation vers une semaine passée/future) : pas de sélection à modifier
  final VoidCallback? onModifier;
  // semaine affichée différente de la cible : ses plats et nos avis seulement, avec un bouton pour revenir
  final bool lecture;
  final VoidCallback? onRevenir;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final menu = week['menu'] as Json;
    Widget bouton(String identifiant, IconData icone, String texte, VoidCallback? action) => Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Semantics(identifier: identifiant, child: TextButton.icon(icon: Icon(icone), label: Text(texte), onPressed: action)),
      ),
    );

    // une autre semaine que la cible : ses plats et nos avis, pas le planning jour par jour
    if (lecture) {
      return ListView(
        padding: sousLaBarre(context, EdgeInsets.zero),
        children: [
          PlatsDeLaSemaine(week['semaine'] as String, List<Json>.from(menu['plats'])),
          bouton('revenir-semaine', LucideIcons.undo2, context.t.semRevenir, onRevenir),
        ],
      );
    }

    final semaine = [for (var j = 1; j <= 7; j++) RepasDuJour(s, week, j)];
    final absences = Absences(week);
    final depart = absences.depart?.$1;
    final passes = semaine.where((r) => r.passe).toList();
    // une allergie déclarée après la validation, un allergène écrit dans une recette, ou un plat servi après ce qu'il se garde : à lire avant de cuisiner
    final alertes = List<Json>.from(week['rapport']?['errors'] ?? const []).where((e) => e['code'] == 'allergene' || e['code'] == 'conservation');

    return RefreshIndicator(
      onRefresh: s.refresh,
      child: ListView(
        padding: sousLaBarre(context, EdgeInsets.zero),
        children: [
          for (final e in alertes) Bande(couleur: Theme.of(context).colorScheme.surfaceContainerLow, child: Alerte(e['texte'] as String, icone: LucideIcons.triangleAlert)),
          Jonction(week),
          SansRepas(week),
          CarteSession(week),
          // avant le jour 1, aujourd'hui appartient au plan d'avant ; sur la semaine suivante, à l'active : on ne le répète pas
          if (semaine.first.aujourdhui == 0) const AujourdhuiAilleurs(),
          if (week['foyer_change'] == true) _BanniereFoyerChange(week),
          // une semaine composée en cours de route n'a rien servi avant : pas de « Déjà mangé » vide
          if (passes.any((r) => !r.vide)) BandePasses(passes),
          if (semaine.first.aujourdhui == 0) ..._avantDepart(),
          // le soir des courses passé, sans dépense notée : après le repas du jour, qui reste en haut
          if (!semaine.any((r) => r.estAujourdhui)) const DepenseAttendue(),
          for (final r in semaine.where((r) => !r.passe && r.jour > dejaPrevus(week))) ...[
            if (!r.vide || !absences.jourVide(r.jour)) ..._jour(r),
            if (r.estAujourdhui) ...[..._avantDepart(), const DepenseAttendue()],
            if (r.jour == depart) BandeDepart(absences),
          ],
          LigneAbsents(week),
          if (depart == null) const SejourProche(),
          // le plan d'abord ; ce qui attend au froid et les restes servent avant les prochaines courses
          BandeCongelateur(week),
          // la session finie n'a plus de bande en haut : une étape cochée par erreur se rouvre d'ici
          if (sessionFinie(week) && week['semaine'] == s.semaine) bouton('revoir-cuisine', LucideIcons.cookingPot, context.t.cuiRevoirEtapes, () => ouvrirCuisine(context)),
          bouton('modifier-selection', LucideIcons.pencil, context.t.semModifierSelection, onModifier),
        ],
      ),
    );
  }

  List<Widget> _avantDepart() => [if (week['avant_depart'] case final Json a) BandeAvantDepart(a)];

  List<Widget> _jour(RepasDuJour r) => [
    r.estAujourdhui ? BandeAujourdhui(r) : BandeJour(r),
    // le jour du départ, « à finir avant » le dit déjà
    if (r.aFinir.$1.isNotEmpty && (week['avant_depart'] == null || r.jour != Absences(week).depart?.$1)) BandeLimite(r),
  ];
}

// Le foyer a changé depuis la dernière validation : la liste et le déroulé en cours ne reflètent plus les profils actuels.
class _BanniereFoyerChange extends StatelessWidget {
  const _BanniereFoyerChange(this.week);

  final Json week;

  Future<void> _recalculer(BuildContext context) async {
    final s = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final t = context.t;
    await run(context, () async {
      final inchange = await s.valider(week['semaine'] as String);
      messenger.showSnackBar(snack(inchange ? t.semRienChange : t.semDerouleRecalcule));
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Bande(
      couleur: scheme.surfaceContainerLow,
      marge: const EdgeInsets.fromLTRB(20, 8, 10, 8),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(quoiDeChange(context, week), style: theme.textTheme.titleSmall?.copyWith(color: scheme.onSurface)),
          TextButton(onPressed: () => _recalculer(context), child: Text(context.t.semRecalculer)),
        ],
      ),
    );
  }
}
