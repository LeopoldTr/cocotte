import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/bande.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../semaine/repas_du_jour.dart' show minuscule;
import 'allergies.dart';
import 'doses.dart';
import 'recette_widgets.dart';

// Les onglets restent en haut quand la cocotte et le nom ont défilé.
class OngletsFixes extends SliverPersistentHeaderDelegate {
  const OngletsFixes(this.tabBar);

  final TabBar tabBar;

  @override
  double get minExtent => tabBar.preferredSize.height;
  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => ColoredBox(color: Theme.of(context).colorScheme.surface, child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: tabBar));

  @override
  bool shouldRebuild(OngletsFixes oldDelegate) => tabBar != oldDelegate.tabBar;
}

// Un onglet doit s'injecter dans le SliverOverlapAbsorber du NestedScrollView parent : sans ça, le
// TabBarView ne sait plus répartir le scroll vertical entre l'en-tête et l'onglet et perd le swipe horizontal.
Widget _onglet(String cle, BuildContext context, Color fond, List<Widget> enfants) => ColoredBox(
  color: fond,
  child: CustomScrollView(
    key: PageStorageKey(cle),
    slivers: [
      SliverOverlapInjector(handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context)),
      SliverList(delegate: SliverChildListDelegate(enfants)),
    ],
  ),
);

const _marge = EdgeInsets.fromLTRB(20, 14, 20, 18);

// Une section d'un onglet : sa bande, son titre, ce qu'elle dit.
class _Section extends StatelessWidget {
  const _Section(this.titre, this.enfants, {this.fond});

  final String titre;
  final List<Widget> enfants;
  final Teinte? fond;

  @override
  Widget build(BuildContext context) => Bande(
    couleur: fond?.de(context) ?? Colors.transparent,
    marge: _marge,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(container: true, header: true, child: Text(titre, textScaler: echelleTitre(context), style: Theme.of(context).textTheme.headlineSmall)),
        const SizedBox(height: 6),
        ...enfants,
      ],
    ),
  );
}

// Les doses pour les parts affichées en bas de la fiche, puis ce qu'il est bon de savoir et les allergènes comme sur un emballage.
class IngredientsOnglet extends StatelessWidget {
  const IngredientsOnglet({super.key, required this.ingredients, required this.facteur, required this.faits, required this.phraseAllergenes});

  final List<Json> ingredients;
  final num facteur;
  // une phrase par fait : la cuisine et le régime, la garde, la saison
  final List<String> faits;
  final String? phraseAllergenes;

  @override
  Widget build(BuildContext context) {
    final texte = Theme.of(context).textTheme.bodyLarge;
    final s = AppScope.of(context);
    // ce que quelqu'un d'ici ne peut pas manger passe en tête
    bool evite(Json l) => allergenesEvites(s, l['nom'] as String).isNotEmpty;
    return _onglet('ingredients', context, Theme.of(context).colorScheme.surface, [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
        child: Column(children: [for (final l in [...ingredients.where(evite), ...ingredients.where((l) => !evite(l))]) LigneIngredient(l, facteur: facteur)]),
      ),
      if (faits.isNotEmpty) _Section(context.t.recBonASavoir, fond: Teinte.menthe, [for (final f in faits) Text(f, style: texte)]),
      if (phraseAllergenes != null) _Section(context.t.recAllergenes, fond: Teinte.lavande, [Text(phraseAllergenes!, style: texte)]),
    ]);
  }
}

// Le jour J en tête (ce qu'on prépare différemment ce jour-là), puis les étapes et le rangement.
class EtapesOnglet extends StatelessWidget {
  const EtapesOnglet({super.key, required this.etapes, required this.p, required this.base, required this.rangement, required this.jourJ});

  final List<Json> etapes;
  final int p;
  final int base;
  final String? rangement;
  final String jourJ;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.t;
    final total = etapes.fold<num>(0, (t, e) => t + (e['min'] as num));
    return _onglet('etapes', context, Teinte.pois.de(context), [
      if (jourJ.isNotEmpty) _Section(t.recJourJ, fond: Teinte.radis, [Text(jourJ, style: theme.textTheme.bodyLarge)]),
      _Section(t.recOnFaitComment, [
        Text(duree(total), style: theme.textTheme.titleMedium),
        if (p != base) Text(t.recDosesAjustees(portionsDe(p), base), style: theme.textTheme.bodyMedium),
        const SizedBox(height: 4),
        for (final (i, e) in etapes.indexed) EtapeVue(i + 1, e, facteur: p / base),
      ]),
      if (rangement != null && rangement!.isNotEmpty) _Section(t.recRangement, fond: Teinte.ciel, [Text(rangement!, style: theme.textTheme.bodyLarge)]),
    ]);
  }
}

// Les repères chiffrés, l'empreinte, puis les avis de la semaine : ce qu'on consulte après coup, pas pendant la cuisson.
class NutritionOnglet extends StatelessWidget {
  const NutritionOnglet({
    super.key,
    required this.n,
    required this.atouts,
    required this.alertesNutrition,
    required this.incomplet,
    required this.enfants,
    required this.mangee,
    required this.maNote,
    required this.noter,
    required this.notes,
    this.empreinte,
  });

  final Widget? empreinte;
  final Json n;
  // « Riche en fibres », « Peu salé »
  final List<String> atouts;
  final List<String> alertesNutrition;
  final List<String> incomplet;
  final bool enfants;
  final String? mangee;
  final String? maNote;
  final Future<void> Function(String) noter;
  final List<Json> notes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final texte = theme.textTheme.bodyLarge;
    final t = context.t;
    final kcal = n['kcal'] as num;
    String g(num v) => '${nombreCourt(v)} g';
    Widget ligne(String valeur, String nom, {bool dont = false}) => MergeSemantics(
      child: Padding(
        padding: EdgeInsets.only(left: dont ? 18 : 0, top: 3, bottom: 3),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 10,
          children: [
            ConstrainedBox(constraints: BoxConstraints(minWidth: dont ? 74 : 92), child: Text(valeur, textScaler: echelleTitre(context), style: theme.textTheme.titleLarge?.copyWith(fontSize: dont ? 18 : 23))),
            Text(nom, style: texte?.copyWith(fontSize: dont ? 16 : 17)),
          ],
        ),
      ),
    );
    return _onglet('nutrition', context, Teinte.lavande.de(context), [
      if (alertesNutrition.isNotEmpty)
        _Section(t.recAlertesNutrition(alertesNutrition.length), fond: Teinte.radis, [for (final a in alertesNutrition) Text(a, style: texte)]),
      _Section(t.recParPortion, [
        Semantics(
          label: incomplet.isEmpty ? t.recKcalLu(kcal.round()) : t.recKcalLuMin(kcal.round()),
          excludeSemantics: true,
          child: Text.rich(
            TextSpan(
              text: '${incomplet.isEmpty ? '' : '≥ '}${kcal.round()}',
              style: theme.textTheme.displayLarge?.copyWith(fontSize: 64),
              children: [TextSpan(text: ' ${t.recKcalLaPart}', style: theme.textTheme.titleLarge)],
            ),
            textScaler: echelleTitre(context),
          ),
        ),
        if (atouts.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(majuscule(atouts.map(minuscule).join(', ')), style: theme.textTheme.titleMedium)),
        ligne(g(n['proteines']), t.recProteines),
        ligne(g(n['glucides']), t.recGlucides),
        ligne(g(n['sucres'] ?? 0), t.recDontSucres, dont: true),
        ligne(g(n['lipides']), t.recMatieresGrasses),
        ligne(g(n['ags']), t.recDontSaturees, dont: true),
        ligne(g(n['fibres']), t.recFibres),
        ligne(g(n['sel']), t.recSel),
        const SizedBox(height: 10),
        if (incomplet.isNotEmpty) Text(t.recSousEstimees(incomplet.join(', ')), style: texte),
        if (enfants) Text(t.recPortionEnfant((kcal / 2).round(), decimal((n['sel'] as num) / 2, 1)), style: theme.textTheme.titleMedium),
        Text('${t.recReperes}${enfants ? t.recReperesEnfant : ''}.', style: texte),
      ]),
      if (empreinte != null) _Section(t.recEmpreinteCarbone, fond: Teinte.menthe, [empreinte!]),
      if (mangee != null || notes.isNotEmpty)
        _Section(t.recRetours, fond: Teinte.ciel, [
          if (mangee != null)
            Row(
              children: [
                Expanded(child: Text(t.recTonAvis(t.semaineDuMinuscule(dateSemaine(mangee!))), style: theme.textTheme.titleMedium)),
                for (final (note, icone, aide) in [('top', LucideIcons.thumbsUp, t.recAdore), ('bof', LucideIcons.thumbsDown, t.recPasAime)])
                  IconButton.filled(
                    style: IconButton.styleFrom(minimumSize: const Size(52, 52), backgroundColor: maNote == note ? theme.colorScheme.onSurface : Colors.transparent, foregroundColor: maNote == note ? theme.colorScheme.surface : theme.colorScheme.onSurface),
                    tooltip: aide,
                    isSelected: maNote == note,
                    icon: Icon(icone),
                    onPressed: () => noter(note),
                  ),
              ],
            ),
          for (final note in notes)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(switch (note['note']) {
                      'top' => t.recMembreAdore(note['membre'] as String),
                      'bien' => t.recMembreAime(note['membre'] as String),
                      'bof' => t.recMembreBof(note['membre'] as String),
                      _ => '${note['membre']} ${note['note']}',
                    }, style: theme.textTheme.titleMedium),
                    Text([semaineDu(note['semaine'] as String), if ((note['retour'] as String? ?? '').isNotEmpty) note['retour']].join('. '), style: texte),
                  ],
                ),
              ),
            ),
        ]),
    ]);
  }
}
