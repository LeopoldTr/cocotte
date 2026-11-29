import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'aujourdhui.dart';
import 'menu_repas.dart';
import 'semaine_page.dart';

// Un jour du plan validé : midi et soir, et ce qu'il faut sortir du congélateur le soir pour le lendemain.
class JourValide extends StatelessWidget {
  const JourValide({super.key, required this.week, required this.jour, required this.date, required this.aujourdhui});

  final Json week;
  final int jour;
  final DateTime date;
  // 0 : aujourd'hui n'est pas dans ce plan
  final int aujourdhui;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final menu = week['menu'] as Json;
    // le vrai jour de la semaine : le plan ne commence pas forcément lundi
    final nom = jours[date.weekday - 1];
    final id = joursId[date.weekday - 1];
    final creneaux = planning(week['rapport'] as Json?);
    final nonCouverts = List<Json>.from(menu['non_couverts'] ?? const []);
    // un jour passé ne se décongèle plus ; le jour 7, le lendemain est dans le plan suivant
    final aSortir = jour < aujourdhui
        ? const <Service>[]
        : [
            for (final srv in creneaux)
              if (srv.jour == jour + 1 && srv.congele) srv,
          ];

    List<String> manquantsDe(String moment) => [
      for (final nc in nonCouverts)
        if (nc['jour'] == jour && nc['moment'] == moment)
          for (final id in List<String>.from(nc['mangeurs'])) s.membre(id)?['nom'] as String? ?? id,
    ];

    Widget plat(Service srv) {
      final qui = noms(context, srv.mangeurs);
      final ouvrir = s.recette(srv.id) == null ? null : () => ouvrirRecette(context, srv.id, portions: portionsCuisinees(menu, srv.id) ?? srv.parts);
      // annoncé comme bouton : TalkBack dit qu'un toucher ouvre la recette
      return Semantics(
        key: ValueKey((jour, srv.moment, srv.id, srv.mangeurs.join(','))),
        identifier: 'repas-$id-${srv.moment}',
        button: ouvrir != null,
        child: InkWell(
          onTap: ouvrir,
          borderRadius: Arrondi.moyen,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Padding(padding: const EdgeInsets.only(right: 12), child: IllustrationRecette(srv.id, largeur: 48)),
                if (srv.congele) const Padding(padding: EdgeInsets.only(right: 4), child: PictoImage(Picto.congelateur, taille: 16)),
                Expanded(child: Text('${srv.plat} · ${portionsDe(srv.parts)}${qui.isEmpty ? '' : ' · $qui'}')),
                for (final id in srv.mangeurs)
                  if (grille(s.membre(id) ?? const {}, date.weekday, srv.moment) == 'emporter')
                    Tooltip(
                      message: t.grilleEmporter,
                      child: const Padding(padding: EdgeInsets.only(left: 4), child: PictoImage(Picto.boite, taille: 16)),
                    ),
                // un repas déjà passé ne s'échange plus
                if (jour >= aujourdhui)
                  Semantics(
                    key: ValueKey('options-$id-${srv.moment}'),
                    identifier: 'options-$id-${srv.moment}',
                    child: IconButton(
                      tooltip: t.semOptionsPlat(srv.plat, nom, momentTexte(srv.moment)),
                      icon: const Icon(LucideIcons.ellipsisVertical),
                      onPressed: () => menuRepas(context, week, srv, creneaux, max(aujourdhui, 1)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    Widget creneau(String moment, Picto icone) {
      final ps = creneaux.where((srv) => srv.jour == jour && srv.moment == moment).toList();
      final manquants = manquantsDe(moment);
      if (ps.isEmpty && manquants.isEmpty) return const SizedBox();
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PictoImage(icone, taille: 18),
                const SizedBox(width: 8),
                Text(moment == 'midi' ? t.semCreneauMidi : t.semCreneauSoir, style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
            const SizedBox(height: 4),
            for (final srv in ps) plat(srv),
            if (manquants.isNotEmpty) Alerte(t.semRienPrevuPour(majuscule(nom), momentTexte(moment), manquants.join(', '))),
          ],
        ),
      );
    }

    final vide = !creneaux.any((srv) => srv.jour == jour) && !nonCouverts.any((nc) => nc['jour'] == jour);
    // pleine largeur même un jour vide : AnimatedSwitcher centre son enfant sans l'étirer
    return SizedBox(
      width: double.infinity,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (jour == aujourdhui) Text(t.semAujourdhui, style: theme.textTheme.labelLarge?.copyWith(color: scheme.primary)),
              Semantics(header: true, child: Text('${majuscule(nom)} ${jourDuMois(date)}', style: theme.textTheme.titleMedium)),
              if (vide)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(t.semRienCeJour, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                ),
              creneau('midi', Picto.midi),
              creneau('soir', Picto.soir),
              for (final srv in aSortir) RappelDecongelation(srv, ceSoir: jour == aujourdhui, marge: const EdgeInsets.only(top: 8, right: 8)),
            ],
          ),
        ),
      ),
    );
  }
}
