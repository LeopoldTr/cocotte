import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/bande.dart';
import '../core/cocotte.dart';
import '../core/icones.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import '../semaine/repas_du_jour.dart' show minuscule;
import 'filtres.dart';

// La page des filtres : on règle un brouillon, le titre et ses cocottes disent ce qu'il garde ; rien ne change avant « Voir ».
Future<Filtres?> choisirFiltres(BuildContext context, Filtres f, {required List<Json> recettes, required List<String> cuisines}) {
  final s = AppScope.of(context);
  return Navigator.of(context).push<Filtres>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => AppScope(state: s, child: _PageFiltres(f.copie(), recettes: recettes, cuisines: cuisines)),
    ),
  );
}

class _PageFiltres extends StatefulWidget {
  const _PageFiltres(this.f, {required this.recettes, required this.cuisines});

  final Filtres f;
  final List<Json> recettes;
  final List<String> cuisines;

  @override
  State<_PageFiltres> createState() => _PageFiltresState();
}

class _PageFiltresState extends State<_PageFiltres> {
  late Filtres f = widget.f;

  Widget _section(Color fond, String titre, Widget mots) => Bande(
    couleur: fond,
    marge: const EdgeInsets.fromLTRB(20, 10, 20, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(container: true, header: true, child: Text(titre, style: Theme.of(context).textTheme.titleMedium)),
        mots,
      ],
    ),
  );

  Widget _un<T>(String id, List<(T, String)> paliers, T valeur, void Function(T) choisir) => ChoixMots<T>(
    [for (final (v, texte) in paliers) (valeur: v, texte: texte, id: '$id-$v', lu: null)],
    choisis: {valeur},
    onChoisir: (v) => setState(() => choisir(v)),
  );

  // une valeur de plus ou de moins dans un choix multiple
  void _basculer<T>(Set<T> choisis, T v) => setState(() => choisis.contains(v) ? choisis.remove(v) : choisis.add(v));

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final gardees = widget.recettes.where(f.garde).toList();
    final n = gardees.length;
    return Scaffold(
      // en barre du bas : un message passager se pose au-dessus de « Voir », jamais dessus
      bottomNavigationBar: _Pied(n, onEffacer: () => setState(() => f = Filtres()), onVoir: () => Navigator.pop(context, f)),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            _Tete(n == 0 ? t.recAucunPlatNeVa : t.recPlatsVont(n), [for (final r in gardees.take(3)) r['id'] as String]),
            _section(Teinte.pois.de(context), t.recPrixMaxParPortion, _un('filtres-prix', [(0, t.recPeuImporte), for (final p in Filtres.prix) (p, t.recPrixPalier(p))], f.prixMax, (v) => f.prixMax = v)),
            _section(Teinte.ciel.de(context), t.recTempsTotalMax, _un('filtres-temps', [(0, t.recPeuImporte), for (final m in Filtres.minutes) (m, dureeCourte(m))], f.minutesMax, (v) => f.minutesMax = v)),
            _section(Teinte.radis.de(context), t.recDejaCuisineIci, _un('filtres-deja', [for (final d in DejaFaite.values) (d.index, d.label)], f.dejaFaite.index, (v) => f.dejaFaite = DejaFaite.values[v])),
            _section(
              Teinte.lavande.de(context),
              t.champRegime,
              ChoixMots<Regime>(
                [for (final g in Regime.values) (valeur: g, texte: minuscule(g.label), id: 'filtres-regime-${g.name}', lu: null)],
                choisis: f.regimes,
                plusieurs: true,
                onChoisir: (g) => _basculer(f.regimes, g),
              ),
            ),
            if (widget.cuisines.isNotEmpty)
              _section(
                Teinte.menthe.de(context),
                t.recCuisine,
                ChoixMots<String>(
                  [for (final c in widget.cuisines) (valeur: c, texte: nomCuisine(c), id: 'filtres-cuisine-${repere(c)}', lu: null)],
                  choisis: f.pays,
                  plusieurs: true,
                  onChoisir: (c) => _basculer(f.pays, c),
                ),
              ),
            _section(
              Theme.of(context).colorScheme.surface,
              t.recAimesChezVous,
              ChoixMots<bool>(
                [(valeur: false, texte: t.recTousLesPlats, id: null, lu: null), (valeur: true, texte: t.recSeulementAimees, id: 'filtres-aimees', lu: null)],
                choisis: {f.aimees},
                onChoisir: (v) => setState(() => f.aimees = v),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tete extends StatelessWidget {
  const _Tete(this.titre, this.ids);

  final String titre;
  final List<String> ids;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 6, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Padding(padding: const EdgeInsets.only(top: 6), child: Semantics(container: true, header: true, liveRegion: true, child: Text(titre, textScaler: echelleTitre(context), style: Theme.of(context).textTheme.displaySmall)))),
              IconButton(tooltip: MaterialLocalizations.of(context).closeButtonTooltip, color: Theme.of(context).colorScheme.onSurface, icon: const Icon(LucideIcons.x), onPressed: () => Navigator.pop(context)),
            ],
          ),
        ),
        // les premières recettes gardées, posées derrière la première bande
        SizedBox(
          height: 74,
          child: OverflowBox(
            maxHeight: 110,
            alignment: Alignment.topLeft,
            child: Row(children: [for (final id in ids) Expanded(child: FittedBox(child: CocotteRecette(id, largeur: 116, angle: -14))), for (var i = ids.length; i < 3; i++) const Spacer()]),
          ),
        ),
      ],
    ),
  );
}

// Le pied d'encre : tout effacer, ou voir ce que le brouillon garde.
class _Pied extends StatelessWidget {
  const _Pied(this.n, {required this.onEffacer, required this.onVoir});

  final int n;
  final VoidCallback onEffacer, onVoir;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final (fond, texte) = BandeEncre.couleurs(context);
    return ColoredBox(
      color: fond,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  identifier: 'filtres-reinitialiser',
                  child: TextButton(style: TextButton.styleFrom(foregroundColor: texte, minimumSize: const Size(48, 56), textStyle: Theme.of(context).textTheme.titleMedium), onPressed: onEffacer, child: Text(t.recReinitialiser)),
                ),
                Semantics(
                  identifier: 'filtres-voir',
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: BandeEncre.bouton, foregroundColor: encre, disabledForegroundColor: texte, disabledBackgroundColor: texte.withValues(alpha: .16), padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10)),
                    onPressed: n == 0 ? null : onVoir,
                    child: Text(n == 0 ? t.recAucuneRecette : t.recVoirN(n)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
