import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/pictos.dart';
import '../l10n/l10n.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/weeks.dart';
import 'semaine_page.dart';

// Les jours avant la session, Ma semaine montre le plan suivant : ici ce qu'on mange aujourd'hui et ce qu'il faut sortir du congélateur ce soir.
class Aujourdhui extends StatelessWidget {
  const Aujourdhui({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = AppScope.of(context);
    // sur la semaine suivante, aujourd'hui appartient à l'active : on ne le répète pas
    if (s.affichee != s.semaine) return const SizedBox();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = s.maintenant;
    final demain = DateTime(now.year, now.month, now.day + 1);
    // l'après-midi, le midi est passé : on regarde jusqu'à demain midi
    final apresMidi = now.hour >= 15;
    // ce soir, la recette du jour se cuisine avant d'être servie
    final cuisinees = s.cuisineesLe(now);
    final soir = s.repas(now, 'soir');
    final repas = [
      if (!apresMidi) (t.semCreneauMidi, Picto.midi, s.repas(now, 'midi')),
      (soir.any((srv) => cuisinees.contains(srv.id)) ? t.semCuisinerCeSoir(t.semCreneauSoir) : t.semCreneauSoir, Picto.soir, soir),
      if (apresMidi) (t.semDemainMidi, Picto.midi, s.repas(demain, 'midi')),
    ];
    final sortir = s.aSortir(now);
    if (repas.every((r) => r.$3.isEmpty) && sortir.isEmpty) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Semantics(header: true, child: Text(t.semAujourdhuiJour(jours[now.weekday - 1]), style: theme.textTheme.titleMedium)),
              ),
              for (final (moment, icon, plats) in repas)
                ListTile(
                  leading: PictoImage(icon),
                  title: Text(
                    plats.isEmpty
                        ? t.semRienDePrevu
                        : plats
                              .map((srv) {
                                final qui = noms(context, srv.mangeurs);
                                return qui.isEmpty ? srv.plat : '${srv.plat} ($qui)';
                              })
                              .join(' · '),
                    style: plats.isEmpty ? TextStyle(color: scheme.onSurfaceVariant) : null,
                  ),
                  subtitle: Text(moment),
                  trailing: plats.length == 1 && s.recette(plats.first.id) != null ? const Icon(LucideIcons.chevronRight) : null,
                  onTap: plats.length == 1 && s.recette(plats.first.id) != null ? () => ouvrirRecette(context, plats.first.id, portions: portionsCuisinees(s.menuDu(now), plats.first.id) ?? plats.first.parts) : null,
                ),
              for (final srv in sortir) RappelDecongelation(srv, marge: const EdgeInsets.fromLTRB(12, 4, 12, 8)),
            ],
          ),
        ),
      ),
    );
  }
}

// Un service congelé du lendemain : on le sort la veille au soir pour qu'il décongèle au frigo.
class RappelDecongelation extends StatelessWidget {
  const RappelDecongelation(this.srv, {super.key, this.ceSoir = true, this.marge = EdgeInsets.zero});

  final Service srv;
  // un autre jour que celui-ci : « le soir », pas « ce soir »
  final bool ceSoir;
  final EdgeInsets marge;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: marge,
      child: Material(
        color: scheme.tertiaryContainer,
        borderRadius: Arrondi.moyen,
        child: ListTile(
          // 12 + 4 : l'icône s'aligne sur celles des repas
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          textColor: scheme.onTertiaryContainer,
          iconColor: scheme.onTertiaryContainer,
          leading: const PictoImage(Picto.congelateur),
          title: Text(ceSoir ? context.t.semASortirCeSoir : context.t.semASortirLeSoir),
          subtitle: Text(context.t.semASortirDetail(srv.plat, portionsDe(srv.parts), momentTexte(srv.moment))),
        ),
      ),
    );
  }
}
