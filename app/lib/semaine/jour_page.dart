import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/bande.dart';
import '../core/cocotte.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'bandes.dart';
import 'congelateur_page.dart';
import 'menu_repas.dart';
import 'remplacer.dart';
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
    final plats = [for (final moment in const ['midi', 'soir']) for (final srv in r.a(moment)) (moment, srv)];
    final teintes = teintesVoisines([for (final (_, srv) in plats) srv.id], page: r.teinte);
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
          padding: sousLaBarre(context, EdgeInsets.zero),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              child: Semantics(
                header: true,
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.nom, textScaler: echelleTitre(context), style: theme.textTheme.displayLarge),
                    Text('${jourDuMois(r.date)}${r.estAujourdhui ? t.semLabelAujourdhui : ''}', style: theme.textTheme.titleMedium),
                  ],
                ),
              ),
            ),
            if (r.vide && r.sansRepas('midi').isEmpty && r.sansRepas('soir').isEmpty) ...[
              const Center(child: Cocotte(email: Email.cobalt, largeur: 250)),
              Padding(padding: const EdgeInsets.fromLTRB(20, 24, 20, 24), child: Text(t.semRienCeJour, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall)),
            ],
            for (final (i, (moment, srv)) in plats.indexed) ...[
              _Plat(r, srv, moment: moment, teinte: teintes[i], seul: r.a(moment).length == 1),
              if (srv == r.a(moment).last && r.sansRepas(moment).isNotEmpty) _Manque(r, moment),
            ],
            for (final moment in const ['midi', 'soir'])
              if (r.a(moment).isEmpty && r.sansRepas(moment).isNotEmpty) _Manque(r, moment),
            if (r.aSortir.isNotEmpty)
              ColoredBox(
                color: theme.colorScheme.surface,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Semantics(header: true, child: Text(r.estAujourdhui ? t.semASortirCeSoir : t.semASortirLeSoir, style: theme.textTheme.titleLarge)),
                      PartsCongelees(r.aSortir, moment: true),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// Quelqu'un sans plat à ce repas : à l'encre, pour ne pas passer inaperçu entre deux cocottes
class _Manque extends StatelessWidget {
  const _Manque(this.r, this.moment);

  final RepasDuJour r;
  final String moment;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final (fond, texte) = BandeEncre.couleurs(context);
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(color: texte);
    final semaine = r.week['semaine'] as String;
    // un déjeuner se cuisine la veille : celui d'aujourd'hui ne se remplit plus
    final possible = !r.passe && !(r.estAujourdhui && moment == 'midi') && r.s.modifiable && r.s.affichee == semaine;
    return Bande(
      couleur: fond,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.semRienPrevuPour(r.nom, momentTexte(moment), r.sansRepas(moment).join(', ')), style: style),
          if (possible)
            Semantics(
              key: ValueKey('remplir-${r.id}-$moment'),
              identifier: 'remplir-${r.id}-$moment',
              child: TextButton(
                style: TextButton.styleFrom(padding: const EdgeInsets.only(right: 12), minimumSize: const Size(48, 48), alignment: Alignment.centerLeft, foregroundColor: texte),
                onPressed: () => remplirRepas(context, semaine, jour: r.jour, moment: moment, quand: '${jourDe(r.week, r.jour)} ${momentTexte(moment)}'),
                child: Text(t.semChoisirUnPlat, style: TextStyle(color: texte, decoration: TextDecoration.underline, decorationColor: texte, decorationThickness: 2)),
              ),
            ),
        ],
      ),
    );
  }
}

// Un plat du jour en grand : sa cocotte déborde à droite, à gauche quand, quoi, pour qui ; sa fiche au toucher.
class _Plat extends StatelessWidget {
  const _Plat(this.r, this.srv, {required this.moment, required this.teinte, required this.seul});

  final RepasDuJour r;
  final Service srv;
  final String moment;
  final Teinte teinte;
  // seul plat de ce repas : la plus grande cocotte
  final bool seul;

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
    // mangé puis cuisiné à nouveau, le plat d'avant a un autre identifiant que sa recette
    final fiche = (s.recette(srv.id) ?? s.recetteNommee(srv.plat))?['id'] as String?;
    final ouvrir = fiche == null ? null : () => ouvrirRecette(context, fiche, portions: portionsCuisinees(r.week['menu'], srv.id) ?? srv.parts);
    final mange = r.passe || (r.estAujourdhui && srv.moment == 'midi' && s.maintenant.hour >= 15);
    // un repas déjà passé ne s'échange plus, ni celui d'un plan qui n'est plus affiché
    final modifiable = !r.passe && s.modifiable && s.affichee == r.week['semaine'];
    final grand = texteAgrandi(context);
    final pot = seul ? 236.0 : 176.0;
    final deborde = seul ? 52.0 : 34.0;
    return LayoutBuilder(
      builder: (context, c) {
        final place = grand ? c.maxWidth - 40 : c.maxWidth - 20 - (pot - deborde) + 6;
        final cocotte = CocotteRecette(srv.id, largeur: pot, fermee: mange, angle: moment == 'midi' ? -18 : 22);
        final mots = SizedBox(
          width: place,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(moment == 'midi' ? t.semCreneauMidi : t.semCreneauSoir, style: theme.textTheme.titleMedium),
              Text(srv.plat, textScaler: echelleTitre(context), style: styleAjuste(context, srv.plat, (seul ? theme.textTheme.headlineMedium : theme.textTheme.titleLarge)!, place)),
              const SizedBox(height: 6),
              Text([portionsDe(srv.parts), if (qui.isNotEmpty) qui].join(', '), style: theme.textTheme.titleSmall),
              if (mange) LigneIcone(LucideIcons.check, majuscule(t.semMange)),
              if (!mange && r.cuisineeCeJour(srv)) LigneIcone(LucideIcons.cookingPot, r.estAujourdhui ? t.semACuisinerCeSoir : t.semACuisinerLeSoir),
              if (srv.congele) LigneIcone(LucideIcons.snowflake, t.semCongele),
              if (boites.isNotEmpty) LigneIcone(LucideIcons.package, t.semEmporterPour(noms(context, boites))),
              if (modifiable)
                Semantics(
                  key: ValueKey('options-${r.id}-${srv.moment}'),
                  identifier: 'options-${r.id}-${srv.moment}',
                  child: TextButton(
                    style: TextButton.styleFrom(padding: const EdgeInsets.only(right: 12), minimumSize: const Size(48, 48), alignment: Alignment.centerLeft),
                    onPressed: () => menuRepas(context, r.week, srv, r.creneaux, r.aujourdhui == 0 ? 1 : r.aujourdhui, teinte),
                    child: Text(t.semChanger, semanticsLabel: t.semOptionsPlat(srv.plat, jours[r.date.weekday - 1], momentTexte(srv.moment)), style: const TextStyle(decoration: TextDecoration.underline, decorationThickness: 2)),
                  ),
                ),
            ],
          ),
        );
        return Semantics(
          key: ValueKey((r.jour, srv.moment, srv.id, srv.mangeurs.join(','))),
          identifier: 'repas-${r.id}-${srv.moment}',
          button: ouvrir != null,
          child: Material(
            color: teinte.de(context),
            clipBehavior: Clip.hardEdge,
            child: InkWell(
              onTap: ouvrir,
              child: grand
                  ? Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [cocotte, mots]))
                  : ConstrainedBox(
                      constraints: BoxConstraints(minHeight: Cocotte.hauteur(pot) + 14, minWidth: double.infinity),
                      child: Stack(
                        children: [
                          Positioned(right: -deborde, top: 0, bottom: 0, child: Center(child: cocotte)),
                          Padding(padding: const EdgeInsets.fromLTRB(20, 16, 0, 10), child: mots),
                        ],
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }
}
