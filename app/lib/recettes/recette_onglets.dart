import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/pictos.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'recette_widgets.dart';

// TabBar fixe sous l'illustration qui défile : seul l'en-tête (photo, nom, étiquettes) disparaît au scroll.
class OngletsFixes extends SliverPersistentHeaderDelegate {
  const OngletsFixes(this.tabBar);

  final TabBar tabBar;

  @override
  double get minExtent => tabBar.preferredSize.height;
  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => ColoredBox(color: Theme.of(context).colorScheme.surface, child: tabBar);

  @override
  bool shouldRebuild(OngletsFixes oldDelegate) => tabBar != oldDelegate.tabBar;
}

// Un onglet doit s'injecter dans le SliverOverlapAbsorber du NestedScrollView parent : sans ça, le
// TabBarView ne sait plus répartir le scroll vertical entre l'en-tête et l'onglet et perd le swipe horizontal.
Widget ongletScrollable(String cle, BuildContext context, EdgeInsets padding, List<Widget> enfants) => CustomScrollView(
  key: PageStorageKey(cle),
  slivers: [
    SliverOverlapInjector(handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context)),
    SliverPadding(padding: padding, sliver: SliverList(delegate: SliverChildListDelegate(enfants))),
  ],
);

Widget _stat(BuildContext context, String valeur, String label) {
  final theme = Theme.of(context);
  return MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(valeur, style: theme.textTheme.titleMedium),
        Text(label, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    ),
  );
}

// Sélecteur de portions en tête (les doses affichées suivent), puis la liste, puis les allergènes comme sur un emballage.
class IngredientsOnglet extends StatelessWidget {
  const IngredientsOnglet({
    super.key,
    required this.ingredients,
    required this.p,
    required this.base,
    required this.prevu,
    required this.onPortions,
    required this.etiquettes,
    required this.phraseAllergenes,
  });

  final List<Json> ingredients;
  final int p;
  final int base;
  final int? prevu;
  final ValueChanged<int> onPortions;
  final Json? etiquettes;
  final String? phraseAllergenes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return ongletScrollable('ingredients', context, const EdgeInsets.fromLTRB(16, 16, 16, 32), [
      Align(alignment: Alignment.centerRight, child: Portions(p, onChanged: onPortions)),
      if (prevu != null && p == prevu) Padding(padding: const EdgeInsets.only(top: 4), child: Text(context.t.recPortionsPrevues, style: muted)),
      const SizedBox(height: 8),
      for (final l in ingredients) LigneIngredient(l, facteur: p / base),
      if (phraseAllergenes != null) ...[
        const SizedBox(height: 16),
        Encart(Picto.allergenes, context.t.recAllergenes, phraseAllergenes!, fond: theme.colorScheme.surfaceContainer, encre: theme.colorScheme.onSurface),
      ],
    ]);
  }
}

// Le jour J se réplie comme les autres encarts : un long texte vaut la peine de rester caché par défaut.
class _JourJ extends StatefulWidget {
  const _JourJ(this.texte);

  final String texte;

  @override
  State<_JourJ> createState() => _JourJState();
}

class _JourJState extends State<_JourJ> {
  bool ouvert = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // ponytail: seuil en caractères (~3 lignes à 412 dp), mesurer le texte si ça replie à tort
    final long = widget.texte.length > 150;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Encart(
        Picto.semaine,
        context.t.recJourJ,
        widget.texte,
        fond: scheme.secondaryContainer,
        encre: scheme.onSecondaryContainer,
        ouvert: long ? ouvert : null,
        basculer: long ? () => setState(() => ouvert = !ouvert) : null,
      ),
    );
  }
}

// Le jour J en tête (ce qu'on prépare différemment ce jour-là), puis la durée, les étapes, le rangement.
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
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final total = etapes.fold<num>(0, (t, e) => t + (e['min'] as num));
    return ongletScrollable('etapes', context, const EdgeInsets.fromLTRB(16, 16, 16, 32), [
      if (jourJ.isNotEmpty) _JourJ(jourJ),
      Text(duree(total), style: muted),
      if (p != base)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(context.t.recDosesAjustees(portionsDe(p), base), style: muted),
        ),
      const SizedBox(height: 8),
      for (final (i, e) in etapes.indexed) EtapeVue(i + 1, e, facteur: p / base, derniere: i == etapes.length - 1),
      if (rangement != null && rangement!.isNotEmpty) ...[
        const SizedBox(height: 24),
        Encart(Picto.boite, context.t.recRangement, rangement!, fond: theme.colorScheme.surfaceContainer, encre: theme.colorScheme.onSurface),
      ],
    ]);
  }
}

// Les repères chiffrés, puis les avis de la semaine : ce qu'on consulte après coup, pas pendant la cuisson.
class NutritionOnglet extends StatelessWidget {
  const NutritionOnglet({
    super.key,
    required this.n,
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
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    final t = context.t;
    final kcal = n['kcal'] as num;
    String n1(num v) => decimal(v, 1);
    return ongletScrollable('nutrition', context, const EdgeInsets.fromLTRB(16, 16, 16, 32), [
        for (final a in alertesNutrition) Padding(padding: const EdgeInsets.only(bottom: 8), child: Alerte(a, icone: LucideIcons.triangleAlert)),
        Text(t.recParPortion, style: muted),
        const SizedBox(height: 8),
        Card.filled(
          color: scheme.surfaceContainerLow,
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            // des lignes à la hauteur de leur texte : en grand texte, « matières grasses » passe à la ligne sans déborder
            child: Table(
              children: [
                for (final paire in [
                  [_stat(context, '${kcal.round()}', 'kcal'), _stat(context, '${n1(n['proteines'])} g', t.recProteines)],
                  [_stat(context, '${n1(n['glucides'])} g', t.recGlucides), _stat(context, '${n1(n['sucres'] ?? 0)} g', t.recDontSucres)],
                  [_stat(context, '${n1(n['lipides'])} g', t.recMatieresGrasses), _stat(context, '${n1(n['ags'])} g', t.recDontSaturees)],
                  [_stat(context, '${n1(n['fibres'])} g', t.recFibres), _stat(context, '${n1(n['sel'])} g', t.recSel)],
                ])
                  TableRow(children: [for (final cellule in paire) Padding(padding: const EdgeInsets.only(bottom: 8), child: cellule)]),
              ],
            ),
          ),
        ),
        if (incomplet.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(t.recSousEstimees(incomplet.join(', ')), style: muted),
          ),
        if (enfants)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(t.recPortionEnfant((kcal / 2).round(), n1((n['sel'] as num) / 2)), style: theme.textTheme.bodyLarge),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            '${t.recReperes}${enfants ? t.recReperesEnfant : ''}.',
            style: muted,
          ),
        ),
        if (empreinte != null) ...[
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Semantics(header: true, child: Text(t.recEmpreinteCarbone, style: theme.textTheme.titleMedium)),
          ),
          empreinte!,
        ],
        if (mangee != null || notes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 28, bottom: 8),
            child: Semantics(header: true, child: Text(t.recRetours, style: theme.textTheme.titleLarge)),
          ),
        if (mangee != null)
          Row(
            children: [
              Expanded(child: Text(t.recTonAvis(t.semaineDuMinuscule(dateSemaine(mangee!))), style: muted)),
              IconButton.filledTonal(
                tooltip: t.recAdore,
                isSelected: maNote == 'top',
                icon: const Icon(LucideIcons.thumbsUp),
                onPressed: () => noter('top'),
              ),
              IconButton.filledTonal(
                tooltip: t.recPasAime,
                isSelected: maNote == 'bof',
                icon: const Icon(LucideIcons.thumbsDown),
                onPressed: () => noter('bof'),
              ),
            ],
          ),
        for (final note in notes)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(switch (note['note']) {
              'top' => LucideIcons.thumbsUp,
              'bof' => LucideIcons.thumbsDown,
              _ => LucideIcons.smile,
            }),
            title: Text(switch (note['note']) {
              'top' => t.recMembreAdore(note['membre'] as String),
              'bien' => t.recMembreAime(note['membre'] as String),
              'bof' => t.recMembreBof(note['membre'] as String),
              _ => '${note['membre']} ${note['note']}',
            }),
            subtitle: Text([semaineDu(note['semaine'] as String), if ((note['retour'] as String? ?? '').isNotEmpty) note['retour']].join(' · ')),
          ),
    ]);
  }
}
