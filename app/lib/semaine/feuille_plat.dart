import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/cocotte.dart';
import '../core/feuille.dart';
import '../core/icones.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../recettes/avis_foyer.dart';
import 'bandes.dart';
import 'idees.dart';
import 'remplacer.dart';
import 'repas_du_jour.dart';
import 'semaine_page.dart';

// Tout ce qu'une tuile ne dit pas d'un plat à choisir : ce qu'il est, ses allergènes, le soir où le cuisiner, le remplacer ou l'écarter.
Future<void> ouvrirPlat(
  BuildContext context, {
  required String semaine,
  required String id,
  required Teinte teinte,
  required int pas,
  required int Function() portions,
  required List<String> Function() alertes,
  required ValueChanged<int> onPortions,
  required void Function(int? jour) onJour,
}) => feuille<void>(
  context,
  couleur: teinte.de(context),
  builder: (feuille) {
    final s = AppScope.of(feuille);
    final week = s.semaineDe(semaine)!;
    final proposition = List<Json>.from(week['propositions']).where((p) => p['recette']['id'] == id).firstOrNull;
    final r = s.recette(id) ?? proposition?['recette'] as Json?;
    if (r == null) return const SizedBox();
    final t = feuille.t;
    final theme = Theme.of(feuille);
    final n = portions();
    final e = r['etiquettes'] as Json?;
    final frigo = r['frigo_jours'] as int?;
    final corps = theme.textTheme.bodyLarge;
    // ce qui départage deux idées sans ouvrir leur fiche
    final traits = [
      if (e?['vegetalien'] == true) t.semVegan else if (e?['vegetarien'] == true) t.semVege,
      if (e?['piquant'] == true) t.semPiquant,
      if (frigo != null) frigo == 0 ? t.semMangerLeJourMeme : t.semJoursAuFrigo(frigo),
      if (r['co2_niveau'] == 'faible') t.semCo2Faible,
      if (r['co2_niveau'] == 'eleve') t.semCo2Eleve,
      if ((r['hors_saison'] as List?)?.isNotEmpty == true) t.semHorsSaison,
    ];
    final allergenes = [for (final a in List<String>.from(e?['allergenes'] ?? const [])) s.referentiel.allergene(a)];
    final prix = r['cout_portion'] as num?;
    // les actions ferment la feuille, puis s'ouvrent depuis l'écran
    void puis(void Function() action) {
      Navigator.pop(feuille);
      action();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EnteteFeuille(id: id, titre: r['nom'] as String, details: [[nomCuisine(r['cuisine']), if (prix != null) t.semParPortion(euros(prix))].join(', '), if (n > 0) portionsDe(n)]),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              for (final a in alertes()) LigneIcone(LucideIcons.circleAlert, a),
              if ((r['description'] as String? ?? '').isNotEmpty) Text(r['description'] as String, style: corps),
              if (traits.isNotEmpty) Text(majuscule(traits.map((x) => minuscule(x)).join(', ')), style: corps),
              if (allergenes.isNotEmpty) Text(t.semContient(allergenes.join(', ')), style: theme.textTheme.titleMedium),
              if (s.recette(id)?['avis_foyer'] != null) BadgeFoyer(s.recette(id)!),
              // les demi-paquets se paient entiers
              if (n > 0 && prix != null) Text(t.semTotalConditionnements, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
        if (n > 0) JourCuisson(week, jour: proposition?['jour'] as int?, onJour: onJour, maintenant: s.maintenant),
        if (s.recette(id) != null) ActionFeuille(LucideIcons.bookOpen, t.semVoirRecette, id: 'voir-recette', onTap: () => puis(() => ouvrirRecette(context, id, portions: n, onPortions: onPortions, pas: pas))),
        // choisie côté serveur : 2 ou 3 recettes qui tiennent à sa place
        if ((proposition?['portions'] as int? ?? 0) > 0)
          ActionFeuille(LucideIcons.arrowLeftRight, t.semRemplacerPlat, id: 'remplacer', onTap: () => puis(() => remplacer(context, semaine, r))),
        if (n > 0) ActionFeuille(LucideIcons.minus, t.semRetirerSemaine, id: 'retirer', onTap: () => puis(() => retirerAvecAnnuler(context, semaine, id, r['nom'] as String, n, onPortions))),
        ActionFeuille(LucideIcons.thumbsDown, t.semPasPourNous, id: 'pas-pour-nous', onTap: () => puis(() => pasPourNous(context, r))),
      ],
    );
  },
);

// Le plat dont parle la feuille : sa cocotte, son nom en grand, quand et combien.
class EnteteFeuille extends StatelessWidget {
  const EnteteFeuille({super.key, required this.id, required this.titre, required this.details});

  final String id, titre;
  final List<String> details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mots = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, namesRoute: true, child: Text(titre, textScaler: echelleTitre(context), style: theme.textTheme.headlineMedium)),
        const SizedBox(height: 4),
        for (final d in details) Text(d, style: theme.textTheme.bodyLarge),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 20, 0),
      child: texteAgrandi(context)
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [CocotteRecette(id, largeur: 132), Padding(padding: const EdgeInsets.only(left: 8), child: mots)])
          : Row(spacing: 12, children: [CocotteRecette(id, largeur: 140), Expanded(child: mots)]),
    );
  }
}

// Quand un plat choisi est cuisiné : à la session, ou un soir de la semaine (séjour où l'on cuisine chaque soir).
class JourCuisson extends StatelessWidget {
  const JourCuisson(this.week, {super.key, required this.jour, required this.onJour, required this.maintenant});

  final Json week;
  // le jour de la semaine (1 lundi … 7 dimanche), null pour la session : il suit le plan quand le jour de session change
  final int? jour;
  final void Function(int? jour) onJour;
  // un soir déjà passé (21 h passées le jour même, comme le premier repas servi du serveur) ne se propose plus
  final DateTime maintenant;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final aujourdhui = DateTime(maintenant.year, maintenant.month, maintenant.day);
    bool passe(int d) {
      final date = dateDuJour(week, d);
      return date.isBefore(aujourdhui) || (date == aujourdhui && maintenant.hour >= 21);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(t.semQuandCuisiner, style: Theme.of(context).textTheme.titleMedium)),
          ChoixMots<int?>(
            [
              (valeur: null, texte: t.semCuissonALaSession, id: 'cuisson-session', lu: null),
              // les soirs passés s'effacent, sauf celui déjà choisi
              for (var d = 1; d <= 7; d++)
                if (dateDuJour(week, d).weekday case final w when !passe(d) || w == jour)
                  (valeur: w, texte: t.jourSoir(jours[w - 1]), id: 'cuisson-${jourId(week, d)}', lu: null),
            ],
            choisis: {jour},
            onChoisir: onJour,
          ),
        ],
      ),
    );
  }
}
