import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../l10n/l10n.dart';
import 'filtres.dart';

// La feuille des filtres : on règle un brouillon, le bouton dit combien de recettes il garde ; rien ne change avant « Voir ».
Future<Filtres?> choisirFiltres(BuildContext context, Filtres f, {required List<Json> recettes, required List<String> cuisines}) =>
    showModalBottomSheet<Filtres>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _Feuille(f.copie(), recettes: recettes, cuisines: cuisines),
    );

class _Feuille extends StatefulWidget {
  const _Feuille(this.f, {required this.recettes, required this.cuisines});

  final Filtres f;
  final List<Json> recettes;
  final List<String> cuisines;

  @override
  State<_Feuille> createState() => _FeuilleState();
}

class _FeuilleState extends State<_Feuille> {
  late Filtres f = widget.f;

  void _maj(VoidCallback changer) => setState(changer);

  Widget _section(String titre, Widget contenu) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Semantics(header: true, child: Text(titre, style: Theme.of(context).textTheme.titleMedium)),
        contenu,
      ],
    ),
  );

  Widget _paliers(String id, List<(int, String)> paliers, int valeur, void Function(int) choisir) => Semantics(
    identifier: id,
    child: SegmentedButton<int>(
      showSelectedIcon: false,
      segments: [for (final (v, label) in paliers) ButtonSegment(value: v, label: Text(label))],
      selected: {valeur},
      onSelectionChanged: (s) => _maj(() => choisir(s.first)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.t;
    final n = widget.recettes.where(f.garde).length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Semantics(header: true, child: Text(t.recFiltres, style: theme.textTheme.titleLarge)),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              _section(
                t.recPrixMaxParPortion,
                _paliers('filtres-prix', [(0, t.recTous), for (final p in Filtres.prix) (p, t.recPrixPalier(p))], f.prixMax, (v) => f.prixMax = v),
              ),
              _section(
                t.recTempsTotalMax,
                _paliers('filtres-temps', [(0, t.recTous), for (final m in Filtres.minutes) (m, dureeCourte(m))], f.minutesMax, (v) => f.minutesMax = v),
              ),
              _section(
                t.recDejaCuisinees,
                _paliers('filtres-deja', [for (final d in DejaFaite.values) (d.index, d.label)], f.dejaFaite.index, (v) => f.dejaFaite = DejaFaite.values[v]),
              ),
              _section(
                t.champRegime,
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final g in Regime.values)
                      Semantics(
                        key: ValueKey('filtres-regime-${g.name}'),
                        identifier: 'filtres-regime-${g.name}',
                        child: FilterChip(
                          label: Text(g.label),
                          selected: f.regimes.contains(g),
                          onSelected: (oui) => _maj(() => oui ? f.regimes.add(g) : f.regimes.remove(g)),
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.cuisines.isNotEmpty)
                _section(
                  t.recCuisine,
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in widget.cuisines)
                        FilterChip(
                          avatar: Drapeau(c, size: 18),
                          label: Text(c),
                          selected: f.pays.contains(c),
                          onSelected: (oui) => _maj(() => oui ? f.pays.add(c) : f.pays.remove(c)),
                        ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Semantics(
                  identifier: 'filtres-aimees',
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(t.recSeulementAimees),
                    value: f.aimees,
                    onChanged: (oui) => _maj(() => f.aimees = oui),
                  ),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              spacing: 8,
              children: [
                Semantics(
                  identifier: 'filtres-reinitialiser',
                  child: TextButton(onPressed: () => _maj(() => f = Filtres()), child: Text(t.recReinitialiser)),
                ),
                Expanded(
                  child: Semantics(
                    identifier: 'filtres-voir',
                    child: FilledButton(
                      onPressed: n == 0 ? null : () => Navigator.pop(context, f),
                      child: Text(n == 0 ? t.recAucuneRecette : t.recVoirN(n)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
