import 'dart:math';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/cocotte.dart';
import '../core/dessin_puis_texte.dart';
import '../core/doses.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';
import 'doses_etape.dart';
import 'etape.dart';
import 'gestes.dart';
import 'minuteurs.dart';
import 'seconde.dart';
import 'session.dart';

// La recette affichée en cuisine : l'étape en cours seule, sa cocotte et ce qu'on y verse, son texte dessous.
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
    final globaux = a.etapesDe(widget.plat['id'] as String);
    final total = globaux.length;
    final vue = widget.vue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: PageView.builder(
            controller: _pages,
            itemCount: total,
            onPageChanged: widget.onVue,
            itemBuilder: (_, n) => Stack(
              children: [
                // de près, la fin d'une longue étape s'efface dans la crème, pas dans le fond de la recette
                if (dePres(context, dosesDe(a.steps[globaux[n]], widget.facteur, AppScope.of(context).icones)))
                  const Align(alignment: Alignment.bottomCenter, child: SizedBox(height: 162, width: double.infinity, child: ColoredBox(color: creme))),
                _Fondu(child: _page(context, n, globaux[n])),
              ],
            ),
          ),
        ),
        // les flèches et les points près du pouce, au-dessus du bouton
        SurCreme(
          actif: dePres(context, dosesDe(a.steps[globaux[vue]], widget.facteur, AppScope.of(context).icones)),
          child: Row(
            children: [
              Semantics(
                identifier: 'etape-precedente',
                child: IconButton(icon: const Icon(LucideIcons.chevronLeft), tooltip: context.t.cuiEtapePrecedente, onPressed: vue > 0 ? () => widget.onVue(vue - 1) : null),
              ),
              Expanded(child: total > 1 ? PointsEtapes(faites: [for (final g in globaux) a.fait(g)], vue: vue, onVue: widget.onVue) : const SizedBox()),
              Semantics(
                identifier: 'etape-suivante',
                child: IconButton(icon: const Icon(LucideIcons.chevronRight), tooltip: context.t.cuiEtapeSuivante, onPressed: vue < total - 1 ? () => widget.onVue(vue + 1) : null),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // n : l'étape dans la recette ; i : dans la session
  Widget _page(BuildContext context, int n, int i) {
    final a = widget.a;
    final step = a.steps[i];
    final id = widget.plat['id'] as String;
    final email = couleursDe(id).email;
    final icones = AppScope.of(context).icones;
    final doses = dosesDe(step, widget.facteur, icones);
    // un minuteur de l'étape tourne déjà : pas de quoi en lancer un second
    final libre = a.minuteurLie(i) == null;
    // les minuteurs du milieu de l'étape finissent son texte : un message ne doit jamais les couvrir
    final boutons = libre && minuteursAuMilieu(step).isNotEmpty;
    final texte = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          if (a.fait(i)) EtapeFaite(par: a.faitePar(i)),
          EtapeCuisine(
            step: step,
            facteur: widget.facteur,
            // les doses se lisent déjà en grand : la phrase laisse la place à la suite de l'étape
            taille: doses.isEmpty ? null : 22,
            onMinuteur: libre ? (min) => widget.onMinuteur(n, min) : null,
          ),
          if (a.horsLigne(i))
            Row(
              spacing: 8,
              children: [
                const Icon(LucideIcons.cloudOff, size: 20),
                Expanded(child: Text(context.t.cuiHorsLigneSync)),
                LienSouligne(context.t.semReessayer, onTap: widget.onSynchroniser),
              ],
            ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, c) {
        if (dePres(context, doses)) {
          return SingleChildScrollView(
            padding: EdgeInsets.only(bottom: boutons ? DessinPuisTexte.message : 0),
            child: ConstrainedBox(constraints: BoxConstraints(minHeight: c.maxHeight), child: CocottePenchee(doses, email: email, hauteur: c.maxHeight, dessous: SurCreme(actif: true, child: texte))),
          );
        }
        // plus large que l'écran, ses anses en sortent ; sur un petit téléphone elle laisse voir le début du texte
        final largeur = min(c.maxWidth * 1.31, c.maxHeight * (doses.isEmpty ? .7 : .64) * 270 / 220);
        return SingleChildScrollView(
          padding: EdgeInsets.only(bottom: boutons ? 16 + DessinPuisTexte.message : 16),
          child: DessinPuisTexte(
            hauteur: c.maxHeight - 16,
            boutons: boutons,
            // sans doses à lire dedans, la cocotte peut devenir petite
            mini: doses.isNotEmpty ? .5 : boutons ? .12 : .25,
            dessin: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: SizedBox(
                height: Cocotte.hauteur(largeur) * .98,
                child: OverflowBox(minWidth: 0, minHeight: 0, maxWidth: double.infinity, maxHeight: double.infinity, child: _cocotte(context, step, i, id, email, doses, icones, largeur)),
              ),
            ),
            texte: texte,
          ),
        );
      },
    );
  }

  // Dans la cocotte : le compte à rebours de l'étape, sinon ses doses, sinon ses minutes de cuisson, sinon ses ingrédients.
  Widget _cocotte(BuildContext context, Json step, int i, String id, Email email, List<Dose> doses, Map<String, String> icones, double largeur) {
    if (widget.a.cuisson(i) case final Json m) {
      return ChaqueSeconde(
        actif: true,
        builder: (context) {
          final reste = mmss(finDe(m).difference(widget.a.maintenant));
          return _Temps(reste, lu: context.t.cuiResteCuisson(reste), email: email, largeur: largeur);
        },
      );
    }
    if (doses.isNotEmpty) return CocotteDoses(doses, email: email, largeur: largeur);
    if (minuteurFinal(step) case final int min) return _Temps('$min', dessous: context.t.cuiMin, lu: context.t.cuiMinuteurAvant(min), email: email, largeur: largeur);
    final dessins = dessinsDe(step, icones);
    return dessins.isEmpty ? CocotteRecette(id, largeur: largeur, angle: -12) : Cocotte(email: email, largeur: largeur, angle: -12, contenu: IngredientsDessines(dessins));
  }
}

// la cocotte vue de près : son intérieur clair prend l'écran, et la barre du bas avec lui
bool dePres(BuildContext context, List<Dose> doses) => doses.isNotEmpty && !CocotteDoses.tiennent(context, doses);

// Dans la cocotte, le fond reste clair même en sombre : ce qu'on y pose prend le thème clair.
class SurCreme extends StatelessWidget {
  const SurCreme({super.key, required this.actif, required this.child});

  final bool actif;
  final Widget child;

  @override
  Widget build(BuildContext context) => actif ? Theme(data: theme(Brightness.light), child: Material(color: creme, child: child)) : child;
}

class _Temps extends StatelessWidget {
  const _Temps(this.temps, {this.dessous, required this.lu, required this.email, required this.largeur});

  final String temps, lu;
  final String? dessous;
  final Email email;
  final double largeur;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      label: lu,
      excludeSemantics: true,
      child: Cocotte(
        email: email,
        largeur: largeur,
        angle: -12,
        contenu: ColoredBox(
          color: creme,
          child: FractionallySizedBox(
            widthFactor: .7,
            heightFactor: dessous == null ? .3 : .5,
            child: FittedBox(
              child: Column(
                children: [
                  Text(temps, style: chiffres(t.displayLarge)?.copyWith(color: encre)),
                  if (dessous != null) Text(dessous!, style: t.titleLarge?.copyWith(color: encre)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Un point par étape : faite (plein), à faire (cercle), affichée (plus gros) ; toucher un point y amène.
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
                    width: n == vue ? 22 : 14,
                    height: n == vue ? 22 : 14,
                    decoration: ShapeDecoration(color: fait ? scheme.onSurface : Colors.transparent, shape: CircleBorder(side: BorderSide(color: scheme.onSurface, width: n == vue ? 4 : 2))),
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
