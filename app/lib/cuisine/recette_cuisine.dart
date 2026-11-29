import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/pictos.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'etape.dart';
import 'session.dart';

// La recette affichée en cuisine : l'étape en cours seule, sur toute la largeur, sous ses flèches et ses points.
// On passe d'une étape à l'autre en swipant (PageView), avec les flèches, ou en touchant son point.
class RecetteCuisine extends StatefulWidget {
  const RecetteCuisine({
    super.key,
    required this.a,
    required this.plat,
    required this.facteur,
    required this.vue,
    required this.onVue,
    required this.onMinuteur,
    required this.onSynchroniser,
  });

  final Avancee a;
  final Json plat;
  final num facteur;
  final int vue;
  final void Function(int local) onVue;
  final Future<void> Function(int local, int min) onMinuteur;
  final VoidCallback onSynchroniser;

  @override
  State<RecetteCuisine> createState() => _RecetteCuisineState();
}

class _RecetteCuisineState extends State<RecetteCuisine> {
  late final PageController _pages = PageController(initialPage: widget.vue);

  @override
  void didUpdateWidget(RecetteCuisine old) {
    super.didUpdateWidget(old);
    // changement venu d'ailleurs (flèches, points, changement de recette) : la page suit, après le build en cours
    // (jumpToPage pendant build ferait un setState sur CuisinePage via onPageChanged, interdit par Flutter)
    if (_pages.hasClients && _pages.page?.round() != widget.vue) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pages.hasClients && mounted) _pages.jumpToPage(widget.vue);
      });
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a;
    final theme = Theme.of(context);
    final globaux = a.etapesDe(widget.plat['id'] as String);
    final total = globaux.length;
    final vue = widget.vue;
    if (globaux.every(a.fait)) {
      return ListView(padding: const EdgeInsets.all(16), children: [EmptyCard(context.t.cuiRecetteTerminee(widget.plat['nom'] as String), pose: Pose.bravo)]);
    }
    final i = globaux[vue];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: EnteteEtape(
            numero: vue + 1,
            total: total,
            minutes: a.steps[i]['min'] as num,
            fait: a.fait(i),
            par: a.faitePar(i),
            onPrecedente: vue > 0 ? () => widget.onVue(vue - 1) : null,
            onSuivante: vue < total - 1 ? () => widget.onVue(vue + 1) : null,
          ),
        ),
        if (total > 1) PointsEtapes(faites: [for (final g in globaux) a.fait(g)], vue: vue, onVue: widget.onVue),
        Expanded(
          child: PageView.builder(
            controller: _pages,
            itemCount: total,
            onPageChanged: widget.onVue,
            itemBuilder: (_, n) => _Fondu(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  EtapeCuisine(
                    step: a.steps[globaux[n]],
                    facteur: widget.facteur,
                    // un minuteur de l'étape tourne déjà : pas de quoi en lancer un second
                    onMinuteur: a.minuteurLie(globaux[n]) == null ? (min) => widget.onMinuteur(n, min) : null,
                  ),
                  if (a.horsLigne(globaux[n]))
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          Icon(LucideIcons.cloudOff, size: 14, color: theme.colorScheme.onSurfaceVariant),
                          const SizedBox(width: 4),
                          Expanded(child: Text(context.t.cuiHorsLigneSync)),
                          TextButton(onPressed: widget.onSynchroniser, child: Text(context.t.semReessayer)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// Un point par étape : faite (safran), affichée (anneau), à faire (gris) ; toucher un point y amène.
class PointsEtapes extends StatelessWidget {
  const PointsEtapes({super.key, required this.faites, required this.vue, required this.onVue});

  final List<bool> faites;
  final int vue;
  final void Function(int local) onVue;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        for (final (n, fait) in faites.indexed)
          Semantics(
            key: ValueKey('etape-point-${n + 1}'),
            identifier: 'etape-point-${n + 1}',
            button: true,
            selected: n == vue,
            label: fait ? context.t.cuiEtapeFaiteLabel(n + 1) : context.t.cuiEtapeAFaireLabel(n + 1),
            excludeSemantics: true,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => onVue(n),
              child: SizedBox.square(
                dimension: 48,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: n == vue ? 20 : 14,
                    height: n == vue ? 20 : 14,
                    decoration: ShapeDecoration(
                      color: fait ? scheme.tertiaryContainer : scheme.surfaceContainerHighest,
                      shape: CircleBorder(side: n == vue ? BorderSide(color: scheme.primary, width: 3) : BorderSide.none),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// Le bas d'une étape trop longue s'efface (fonduBas) tant qu'il reste du texte dessous : on voit qu'elle continue.
class _Fondu extends StatefulWidget {
  const _Fondu({required this.child});

  final Widget child;

  @override
  State<_Fondu> createState() => _FonduState();
}

class _FonduState extends State<_Fondu> {
  bool _suite = false;

  bool _lire(ScrollMetrics m) {
    final suite = m.extentAfter > 1;
    if (suite != _suite) setState(() => _suite = suite);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // le fondu sur les 160 derniers dp seulement, le haut de l'étape reste net ; sans suite, il passe sous le bord (même arbre : la liste garde sa position)
    final haut = _suite ? 160 : 0;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => fonduBas.createShader(Rect.fromLTRB(r.left, r.bottom - haut, r.right, r.bottom - haut + 160)),
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) => _lire(n.metrics),
        child: NotificationListener<ScrollNotification>(onNotification: (n) => _lire(n.metrics), child: widget.child),
      ),
    );
  }
}
