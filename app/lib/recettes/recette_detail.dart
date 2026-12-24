
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_600.dart';

import '../core/cocotte.dart';
import '../core/api.dart';
import '../core/icones.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'avis_foyer.dart';
import 'doses.dart';
import 'recette_co2.dart';
import 'recette_editor.dart';
import 'recette_memo.dart';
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
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    final n = r['nutrition'] as Json;
    final base = r['portions'] as int;
    final prevu = widget.prevu;
    // la sélection de l'écran d'origine vise l'ancien id : la copie se choisit directement
    final onPortions = widget.onPortions == null || id == widget.id ? widget.onPortions : (int n) => run(context, () => s.choisir(s.cible, id, n));
    final aime = s.monAvis(r) == 'aime';
    final p = portions ?? prevu ?? base;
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
    final jours = r['frigo_jours'] as int;
    // absentes d'un serveur plus ancien
    final etiquettes = r['etiquettes'] as Json?;
    final atouts = [
      // le régime le plus strict suffit : vegan dit déjà végétarien et sans porc
      if (etiquettes?['vegetalien'] == true)
        (Picto.vegetal, t.recVegan)
      else if (etiquettes?['vegetarien'] == true)
        (Picto.vegetal, t.recRegVegetarien)
      else if (etiquettes?['sans_porc'] == true)
        (Picto.sansPorc, t.recRegSansPorc),
      if (etiquettes?['piquant'] == true) (Picto.piment, t.recPiquant),
      if (kcal > 0 && (n['proteines'] as num) * 4 / kcal >= .2) (Picto.proteines, t.recRicheProteines),
      if (kcal > 0 && (n['fibres'] as num) / kcal * 100 >= 3) (Picto.fibres, t.recRicheFibres),
      if (incomplet.isEmpty && (n['sel'] as num) <= 1) (Picto.peuSale, t.recPeuSale),
    ];
    final allergenesPresents = [for (final a in List<String>.from(etiquettes?['allergenes'] ?? const [])) s.referentiel.allergene(a)];
    final description = r['description'] as String? ?? '';
    // un enfant (part 0,5) mange une demi-portion : ses repères ne sont pas ceux d'un adulte
    final enfants = s.membres.any((m) => (m['profil']?['part'] as num?) == 0.5);
    final alertesNutrition = textes(r['alertes_nutrition']);
    final jourJ = r['jour_j'] as String? ?? '';
    final tabs = [
      Semantics(identifier: 'fiche-ingredients', button: true, child: Tab(text: t.recOngletIngredients)),
      Semantics(identifier: 'fiche-etapes', button: true, child: Tab(text: t.recOngletEtapes)),
      Semantics(identifier: 'fiche-nutrition', button: true, child: Tab(text: t.recOngletNutrition)),
    ];
    return Scaffold(
      appBar: AppBar(
        // TalkBack annonce la fiche par son titre à l'ouverture
        title: Text(r['nom'] as String),
        actions: [
          // le favori du membre, à tout moment, hors de toute semaine
          Semantics(
            identifier: 'favori',
            child: IconButton(
              isSelected: aime,
              tooltip: aime ? t.recRetirerFavoris : t.recAjouterFavoris,
              icon: const Icon(LucideIcons.heart),
              selectedIcon: const Icon(LucideIcons600.heart),
              onPressed: () => _favori(r, aime),
            ),
          ),
          IconButton(tooltip: t.recModifier, icon: const Icon(LucideIcons.pencil), onPressed: () => _modifier(r)),
        ],
      ),
      bottomNavigationBar: onPortions == null
          ? null
          : BarreSelection(
              nom: r['nom'] as String,
              portions:
                  (List<Json>.from(
                            s.semaineDe(s.cible)?['propositions'] ?? const [],
                          ).where((p) => p['recette']['id'] == id).firstOrNull?['portions']
                          as int?) ??
                  0,
              pas: widget.pas,
              onPortions: onPortions,
            ),
      body: DefaultTabController(
        length: tabs.length,
        child: NestedScrollView(
          // SliverOverlapAbsorber/Injector : sans eux, le TabBarView partage son scroll vertical avec le
          // header de façon incohérente et le swipe horizontal entre onglets cesse de répondre.
          headerSliverBuilder: (context, _) => [
            SliverOverlapAbsorber(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
              sliver: SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // en-tête allégé, description comprise : il doit tenir au-dessus de la TabBar sans scroller sur un petit écran (360×640)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 12),
                      child: AspectRatio(aspectRatio: 2, child: FondRecette(id)),
                    ),
                    Semantics(header: true, child: Text(r['nom'] as String, style: theme.textTheme.headlineSmall)),
                    if (description.isNotEmpty) Text(description, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                    const SizedBox(height: 4),
                    // une ligne de méta : ces faits ne sont pas des actions, donc pas de chips
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(padding: const EdgeInsets.only(top: 1, right: 8), child: Drapeau(r['cuisine'], size: 16)),
                        Expanded(
                          child: Text(
                            [
                              r['cuisine'],
                              t.recPrixParPortion(euros(r['cout_portion'] as num)),
                              jours == 0 ? t.recJourMeme : t.recFrigoJours(jours),
                              r['congelable'] == true ? t.recSeCongele : t.recNeSeCongelePas,
                            ].join(' · '),
                            style: muted,
                          ),
                        ),
                      ],
                    ),
                    // la photo est générée : elle ne prouve rien sur le plat, encore moins sur ses allergènes
                    if (r['photo'] == true) Text(t.recImageIllustration, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        // un fait, pas une action : du texte simple, lu seul
                        Semantics(
                          container: true,
                          child: Text.rich(
                            TextSpan(
                              text: '${incomplet.isEmpty ? '' : '≥ '}${kcal.round()}',
                              style: theme.textTheme.titleLarge?.copyWith(color: scheme.primary, fontWeight: FontWeight.w600),
                              children: [TextSpan(text: t.recKcalParPortion, style: muted)],
                            ),
                            semanticsLabel: incomplet.isEmpty ? t.recKcalLu(kcal.round()) : t.recKcalLuMin(kcal.round()),
                          ),
                        ),
                        if (r['avis_foyer'] != null) BadgeFoyer(r),
                        if (r['co2_portion'] != null) Etiquette(t.recCo2Ligne(decimal(r['co2_portion'] as num, 1)), lu: t.recCo2Lu(decimal(r['co2_portion'] as num, 1))),
                        if ((r['hors_saison'] as List?)?.isNotEmpty == true) Etiquette(t.recHorsSaison),
                        for (final (icon, label) in atouts) Etiquette(label, icone: icon),
                        // le détail de chaque alerte vit sous l'onglet Nutrition : ici, une seule puce qui y amène
                        if (alertesNutrition.isNotEmpty)
                          ActionChip(
                            avatar: Icon(LucideIcons.triangleAlert, color: scheme.error, size: 18),
                            label: Text(t.recAlertesNutrition(alertesNutrition.length)),
                            onPressed: () => DefaultTabController.of(context).animateTo(2),
                          ),
                      ],
                    ),
                    // le mémo (« moins de sel, doubler l'ail ») parle de préparation : visible sous tout onglet, replié sur une ligne
                    EncartMemo(recetteId: id, memo: r['memo'] as String? ?? ''),
                  ],
                ),
              ),
              ),
            ),
            SliverPersistentHeader(pinned: true, delegate: OngletsFixes(TabBar(tabs: tabs))),
          ],
          body: TabBarView(
            children: [
              IngredientsOnglet(
                ingredients: List<Json>.from(r['ingredients']),
                p: p,
                base: base,
                prevu: prevu,
                onPortions: (v) => setState(() => portions = v),
                etiquettes: etiquettes,
                phraseAllergenes: etiquettes == null ? null : phraseAllergenes(allergenesPresents, List<String>.from(etiquettes['inconnus'] ?? const []), reglementaires: s.referentiel.allergenes.length),
              ),
              EtapesOnglet(etapes: List<Json>.from(r['etapes']), p: p, base: base, rangement: r['rangement'] as String?, jourJ: jourJ),
              NutritionOnglet(
                n: n,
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
