
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_600.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../semaine/deja_cuisine.dart';
import 'allergies.dart';
import 'avis_foyer.dart';
import 'doses.dart';
import 'recette_co2.dart';
import 'recette_editor.dart';
import 'recette_entete.dart';
import 'recette_onglets.dart';
import 'recette_widgets.dart';

class RecetteDetail extends StatefulWidget {
  const RecetteDetail(this.id, {super.key, this.prevu, this.onPortions, this.pas = 2});

  final String id;
  // portions prévues au menu par l'écran qui ouvre la recette
  final int? prevu;
  // ouverte depuis la sélection : mêmes appels que la carte, pour une barre liée à la sélection
  final void Function(int)? onPortions;
  final int pas;

  @override
  State<RecetteDetail> createState() => _RecetteDetailState();
}

class _RecetteDetailState extends State<RecetteDetail> {
  int? portions;
  // modifier une recette du catalogue en fait une copie au foyer, d'un autre id : la fiche la suit
  late String id = widget.id;
  final _defilement = ScrollController();
  final _nomPasse = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _defilement.addListener(() => _nomPasse.value = _defilement.offset > 260);
  }

  @override
  void dispose() {
    _defilement.dispose();
    _nomPasse.dispose();
    super.dispose();
  }

  // choisie ou au menu, cette semaine ou la précédente, même ouverte depuis Découvrir ou les plats à noter
  bool _dansUnPlan(AppState s) => [s.week, s.semainePassee].whereType<Json>().any(
    (w) => List<Json>.from(w['menu']?['plats'] ?? const []).any((x) => x['id'] == id) || List<Json>.from(w['propositions'] ?? const []).any((x) => x['recette']['id'] == id && x['portions'] as int > 0),
  );

  Future<void> _modifier(Json r) async {
    final s = AppScope.of(context);
    final nouveau = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => AppScope(state: s, child: RecetteEditor(existing: r))));
    if (nouveau != null && nouveau != id && mounted) setState(() => id = nouveau);
  }

  Future<void> _favori(Json r, bool aime) async {
    final s = AppScope.of(context);
    final t = context.t;
    await run(context, () async {
      final premier = await s.donnerAvis(r, aime ? null : 'aime');
      annoncer(aime ? t.recRetireeFavoris : t.recAjouteeFavoris);
      if (premier && mounted) await feterMatch(context, r);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final r = s.recette(id);
    if (r == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(t.recIntrouvable)),
      );
    }
    final theme = Theme.of(context);
    final n = r['nutrition'] as Json;
    final base = r['portions'] as int;
    // la sélection de l'écran d'origine vise l'ancien id : la copie se choisit directement
    final onPortions = widget.onPortions == null || id == widget.id ? widget.onPortions : (int n) => run(context, () => s.choisir(s.cible, id, n));
    final aime = s.monAvis(r) == 'aime';
    // dans la semaine à préparer, les parts sont celles de la sélection : les régler ici les règle là-bas
    final choisies = onPortions == null ? 0 : (List<Json>.from(s.semaineDe(s.cible)?['propositions'] ?? const []).where((p) => p['recette']['id'] == id).firstOrNull?['portions'] as int?) ?? 0;
    final p = choisies > 0 ? choisies : portions ?? widget.prevu ?? base;
    // on ne note qu'un plat au menu d'un plan commencé, sur cette semaine-là
    final mangee =
        [s.week, s.semainePassee]
                .where(
                  (w) =>
                      w != null && !s.maintenant.isBefore(debutPlan(w)) && List<Json>.from(w['menu']?['plats'] ?? const []).any((x) => x['id'] == id),
                )
                .firstOrNull?['semaine']
            as String?;
    final moi = s.me?['membre']?['nom'];
    final maNote = List<Json>.from(r['notes']).where((x) => x['membre'] == moi && x['semaine'] == mangee).firstOrNull?['note'];
    Future<void> noter(String note) async => maNote == note
        ? null
        : run(context, () async {
            await s.api.put('/recettes/$id/note', {'semaine': mangee, 'note': note});
            await s.loadRecettes();
          });
    final incomplet = List<String>.from(r['sans_ciqual'] ?? const []);
    final kcal = n['kcal'] as num;
    // absentes d'un serveur plus ancien
    final etiquettes = r['etiquettes'] as Json?;
    final piquant = etiquettes?['piquant'] == true;
    // le régime le plus strict suffit : vegan dit déjà végétarien et sans porc
    final regime = etiquettes?['vegetalien'] == true
        ? t.recVegan
        : etiquettes?['vegetarien'] == true
        ? t.recRegVegetarien
        : etiquettes?['sans_porc'] == true
        ? t.recRegSansPorc
        : null;
    final horsSaison = List<String>.from(r['hors_saison'] ?? const []);
    final faits = [
      t.recCuisineDe(nomCuisine(r['cuisine'])),
      if (regime != null || piquant) [?regime, if (piquant) t.recPiquant].join(', '),
      majuscule(r['congelable'] == true ? t.recSeCongele : t.recNeSeCongelePas),
      if (horsSaison.isNotEmpty) t.recHorsSaisonNoms(horsSaison.join(', ')),
    ];
    final atouts = [
      if (kcal > 0 && (n['proteines'] as num) * 4 / kcal >= .2) t.recRicheProteines,
      if (kcal > 0 && (n['fibres'] as num) / kcal * 100 >= 3) t.recRicheFibres,
      if (incomplet.isEmpty && (n['sel'] as num) <= 1) t.recPeuSale,
    ];
    final allergenesPresents = [for (final a in List<String>.from(etiquettes?['allergenes'] ?? const [])) s.referentiel.allergene(a)];
    // un enfant (part 0,5) mange une demi-portion : ses repères ne sont pas ceux d'un adulte
    final enfants = s.membres.any((m) => (m['profil']?['part'] as num?) == 0.5);
    final alertesNutrition = textes(r['alertes_nutrition']);
    final tabs = [
      Semantics(identifier: 'fiche-ingredients', button: true, child: Tab(height: 52, text: t.recOngletIngredients)),
      Semantics(identifier: 'fiche-etapes', button: true, child: Tab(height: 52, text: t.recOngletEtapes)),
      Semantics(identifier: 'fiche-nutrition', button: true, child: Tab(height: 52, text: t.recOngletNutrition)),
    ];
    final fond = couleursDe(id).fond.de(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: fond,
        // TalkBack annonce la fiche par son titre à l'ouverture ; à l'œil, il n'apparaît qu'une fois le grand nom passé
        title: ValueListenableBuilder(valueListenable: _nomPasse, builder: (_, passe, nom) => passe ? nom! : Semantics(label: r['nom'] as String, child: const SizedBox(width: 1, height: 1)), child: Text(r['nom'] as String)),
        actions: [
          // le favori du membre, à tout moment, hors de toute semaine
          Semantics(
            identifier: 'favori',
            child: IconButton(
              isSelected: aime,
              // aimée : le cœur s'allume sur une pastille d'encre, un trait plus épais ne se verrait pas
              color: aime ? theme.colorScheme.surface : theme.colorScheme.onSurface,
              style: aime ? IconButton.styleFrom(backgroundColor: theme.colorScheme.onSurface) : null,
              tooltip: aime ? t.recRetirerFavoris : t.recAjouterFavoris,
              icon: const Icon(LucideIcons.heart),
              selectedIcon: const Icon(LucideIcons600.heart, size: 22),
              onPressed: () => _favori(r, aime),
            ),
          ),
          IconButton(tooltip: t.recModifier, color: theme.colorScheme.onSurface, icon: const Icon(LucideIcons.pencil), onPressed: () => _modifier(r)),
        ],
      ),
      // un plat que quelqu'un d'ici ne peut pas manger ne se propose pas ; déjà choisi ou au menu, sa barre reste
      bottomNavigationBar: choisies == 0 && (widget.onPortions != null || (widget.prevu == null && !_dansUnPlan(s))) && allergiesDuFoyer(s, r).any((a) => a.presents.isNotEmpty) ? const _AutrePlat() : BarreParts(
        nom: r['nom'] as String,
        p: p,
        pas: onPortions == null ? 1 : widget.pas,
        choisie: choisies > 0,
        prevue: widget.prevu != null && p == widget.prevu,
        onChanged: (v) => choisies > 0 ? onPortions!(v) : setState(() => portions = v),
        onAjouter: onPortions == null ? null : () => onPortions(p),
        onRetirer: () async {
          if (!await quitteCuisine(context, s.cible, id, r['nom'] as String) || !mounted) return;
          // les doses affichées restent celles qu'on lisait
          setState(() => portions = p);
          onPortions!(0);
        },
      ),
      body: DefaultTabController(
        length: tabs.length,
        child: NestedScrollView(
          controller: _defilement,
          // SliverOverlapAbsorber/Injector : sans eux, le TabBarView partage son scroll vertical avec le
          // header de façon incohérente et le swipe horizontal entre onglets cesse de répondre.
          headerSliverBuilder: (context, _) => [
            SliverOverlapAbsorber(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
              sliver: SliverToBoxAdapter(child: EnteteRecette(r, id: id, alertes: alertesNutrition.length)),
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: OngletsFixes(
                TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  labelPadding: const EdgeInsets.symmetric(horizontal: 12),
                  dividerHeight: 0,
                  indicator: UnderlineTabIndicator(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: theme.colorScheme.onSurface, width: 5)),
                  indicatorSize: TabBarIndicatorSize.label,
                  labelColor: theme.colorScheme.onSurface,
                  unselectedLabelColor: theme.colorScheme.onSurface,
                  labelStyle: theme.textTheme.titleLarge,
                  unselectedLabelStyle: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                  tabs: tabs,
                ),
              ),
            ),
          ],
          body: TabBarView(
            children: [
              IngredientsOnglet(
                ingredients: List<Json>.from(r['ingredients']),
                facteur: p / base,
                faits: faits,
                phraseAllergenes: etiquettes == null ? null : phraseAllergenes(allergenesPresents, List<String>.from(etiquettes['inconnus'] ?? const []), reglementaires: s.referentiel.allergenes.length),
              ),
              EtapesOnglet(etapes: List<Json>.from(r['etapes']), p: p, base: base, rangement: r['rangement'] as String?, jourJ: r['jour_j'] as String? ?? ''),
              NutritionOnglet(
                n: n,
                atouts: atouts,
                alertesNutrition: alertesNutrition,
                incomplet: incomplet,
                enfants: enfants,
                mangee: mangee,
                maNote: maNote as String?,
                noter: noter,
                notes: List<Json>.from(r['notes']),
                empreinte: r['co2_portion'] == null ? null : EmpreinteCo2(r),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AutrePlat extends StatelessWidget {
  const _AutrePlat();

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Semantics(
        identifier: 'voir-autre-plat',
        child: SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.t.recVoirAutrePlat, textAlign: TextAlign.center))),
      ),
    ),
  );
}
