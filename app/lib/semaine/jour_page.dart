import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/cocotte.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'bandes.dart';
import 'menu_repas.dart';
import 'repas_du_jour.dart';
import 'semaine_page.dart';

void ouvrirJour(BuildContext context, RepasDuJour r) => Navigator.of(context).push(
  MaterialPageRoute<void>(builder: (_) => AppScope(state: r.s, child: JourPage(semaine: r.week['semaine'] as String, jour: r.jour))),
);

// Un jour du plan en entier : qui mange quoi, combien, ce qui part en boîte, et le menu de chaque repas. Le jour d'à côté d'un glissé ou d'un toucher.
class JourPage extends StatefulWidget {
  const JourPage({super.key, required this.semaine, required this.jour});

  final String semaine;
  final int jour;

  @override
  State<JourPage> createState() => _JourPageState();
}

class _JourPageState extends State<JourPage> {
  late int jour = widget.jour;

  void _aller(int pas) => setState(() => jour = (jour + pas).clamp(1, 7));

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = AppScope.of(context);
    // relue de l'état : un échange ou un remplacement se voit aussitôt
    final week = s.semaineDe(widget.semaine);
    if (week?['menu'] == null) {
      return Scaffold(appBar: AppBar(), body: ListView(padding: const EdgeInsets.all(20), children: [EmptyCard(t.semAucuneSemaine)]));
    }
    final r = RepasDuJour(s, week!, jour);
    final theme = Theme.of(context);
    final fond = r.teinte.de(context);
    return Scaffold(
      backgroundColor: fond,
      appBar: AppBar(
        backgroundColor: fond,
        actions: [
          Semantics(identifier: 'jour-precedent', child: IconButton(tooltip: t.semJourPrecedent, icon: const Icon(LucideIcons.chevronLeft), onPressed: jour == 1 ? null : () => _aller(-1))),
          Semantics(identifier: 'jour-suivant', child: IconButton(tooltip: t.semJourSuivant, icon: const Icon(LucideIcons.chevronRight), onPressed: jour == 7 ? null : () => _aller(1))),
          const SizedBox(width: 8),
        ],
      ),
      // les chevrons restent l'alternative au glissé (WCAG 2.5.7)
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v.abs() > 200) _aller(v < 0 ? 1 : -1);
        },
        child: ListView(
          key: ValueKey(jour),
          padding: sousLaBarre(context, const EdgeInsets.fromLTRB(20, 0, 8, 24)),
          children: [
            Semantics(
              header: true,
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.nom, textScaler: echelleTitre(context), style: theme.textTheme.displayMedium),
                  Text('${jourDuMois(r.date)}${r.estAujourdhui ? t.semLabelAujourdhui : ''}', style: theme.textTheme.titleMedium),
                ],
              ),
            ),
            if (r.vide && r.sansRepas('midi').isEmpty && r.sansRepas('soir').isEmpty)
              Padding(padding: const EdgeInsets.only(top: 20), child: Text(t.semRienCeJour, style: theme.textTheme.bodyLarge)),
            for (final moment in const ['midi', 'soir'])
              if (r.a(moment).isNotEmpty || r.sansRepas(moment).isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 24, bottom: 4),
                  child: Semantics(header: true, child: Text(moment == 'midi' ? t.semCreneauMidi : t.semCreneauSoir, style: theme.textTheme.headlineSmall)),
                ),
                for (final srv in r.a(moment)) _Plat(r, srv),
                if (r.sansRepas(moment) case final qui when qui.isNotEmpty) LigneIcone(LucideIcons.circleAlert, t.semRienPrevuPour(r.nom, momentTexte(moment), qui.join(', '))),
              ],
            if (r.aSortir.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text(r.estAujourdhui ? t.semASortirCeSoir : t.semASortirLeSoir, style: theme.textTheme.titleLarge),
              for (final srv in r.aSortir) LigneIcone(LucideIcons.snowflake, t.semASortirDetail(srv.plat, portionsDe(srv.parts), momentTexte(srv.moment))),
            ],
          ],
        ),
      ),
    );
  }
}

class _Plat extends StatelessWidget {
  const _Plat(this.r, this.srv);

  final RepasDuJour r;
  final Service srv;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = r.s;
    final theme = Theme.of(context);
    final qui = noms(context, srv.mangeurs);
    final boites = [
      for (final id in srv.mangeurs)
        if (grille(s.membre(id) ?? const {}, r.date.weekday, srv.moment) == 'emporter') id,
    ];
    final ouvrir = s.recette(srv.id) == null ? null : () => ouvrirRecette(context, srv.id, portions: portionsCuisinees(r.week['menu'], srv.id) ?? srv.parts);
    final mange = r.passe || (r.estAujourdhui && srv.moment == 'midi' && s.maintenant.hour >= 15);
    return Row(
      children: [
        Expanded(
          child: Semantics(
            key: ValueKey((r.jour, srv.moment, srv.id, srv.mangeurs.join(','))),
            identifier: 'repas-${r.id}-${srv.moment}',
            button: ouvrir != null,
            child: InkWell(
              onTap: ouvrir,
              borderRadius: Arrondi.moyen,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  spacing: 12,
                  children: [
                    CocotteRecette(srv.id, largeur: texteAgrandi(context) ? 72 : 108, fermee: mange),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(srv.plat, style: theme.textTheme.titleMedium),
                          Text('${portionsDe(srv.parts)}${qui.isEmpty ? '' : ' · $qui'}', style: theme.textTheme.bodyMedium),
                          if (r.cuisineeCeJour(srv)) Text(r.estAujourdhui ? t.semACuisinerCeSoir : t.semACuisinerLeSoir, style: theme.textTheme.titleSmall),
                          if (srv.congele) LigneIcone(LucideIcons.snowflake, t.semCongele),
                          if (boites.isNotEmpty) LigneIcone(LucideIcons.package, t.semEmporterPour(noms(context, boites))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // un repas déjà passé ne s'échange plus, ni celui d'un plan qui n'est plus affiché
        if (!r.passe && s.modifiable && s.affichee == r.week['semaine'])
          Semantics(
            key: ValueKey('options-${r.id}-${srv.moment}'),
            identifier: 'options-${r.id}-${srv.moment}',
            child: IconButton(
              tooltip: t.semOptionsPlat(srv.plat, jours[r.date.weekday - 1], momentTexte(srv.moment)),
              icon: const Icon(LucideIcons.ellipsisVertical),
              onPressed: () => menuRepas(context, r.week, srv, r.creneaux, r.aujourdhui == 0 ? 1 : r.aujourdhui),
            ),
          ),
      ],
    );
  }
}
