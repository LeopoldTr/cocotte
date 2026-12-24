import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/cocotte.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';
import '../semaine/bandes.dart' show texteAgrandi;
import 'filtres.dart';
import 'filtres_feuille.dart';

// La recherche posée sur un trait d'encre : ce qu'on tape passe en grandes lettres, une croix l'efface.
class ChampRecherche extends StatelessWidget {
  const ChampRecherche(this.controller, {super.key, required this.onChange, required this.onEffacer, required this.filtres});

  final TextEditingController controller;
  final VoidCallback onChange, onEffacer;
  final Widget filtres;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.t;
    final encre = theme.colorScheme.onSurface;
    final trait = UnderlineInputBorder(borderSide: BorderSide(color: encre, width: 4));
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 6, 0),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              identifier: 'recherche',
              label: t.recRechercher,
              child: TextField(
                controller: controller,
                textInputAction: TextInputAction.search,
                cursorColor: encre,
                style: theme.textTheme.titleLarge?.copyWith(fontSize: 23, color: encre),
                decoration: InputDecoration(
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  prefixIcon: Icon(LucideIcons.search, size: 26, color: encre),
                  prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 46),
                  hintText: t.recNomDePlat,
                  hintStyle: theme.textTheme.titleMedium?.copyWith(fontSize: 18, height: 23 / 18, fontWeight: FontWeight.w600, color: encre),
                  enabledBorder: trait,
                  focusedBorder: trait,
                ),
                onChanged: (_) => onChange(),
              ),
            ),
          ),
          if (controller.text.isNotEmpty) Semantics(identifier: 'recherche-effacer', child: IconButton(tooltip: t.recEffacerRecherche, color: encre, icon: const Icon(LucideIcons.x), onPressed: onEffacer)),
          filtres,
        ],
      ),
    );
  }
}

// Ouvre la page des filtres ; « Filtres » en toutes lettres quand la place le permet.
class BoutonFiltres extends StatelessWidget {
  const BoutonFiltres(this.f, {super.key, this.court = false, required this.recettes, required this.cuisines, required this.onChange});

  final Filtres f;
  final bool court;
  // les recettes avant filtres (mais après recherche), pour compter ce que la page montrera
  final List<Json> recettes;
  final List<String> cuisines;
  final void Function(Filtres) onChange;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final n = f.puces.length;
    Future<void> ouvrir() async {
      final choisis = await choisirFiltres(context, f, recettes: recettes, cuisines: cuisines);
      if (choisis != null) onChange(choisis);
    }

    final encre = Theme.of(context).colorScheme.onSurface;
    return Semantics(
      identifier: 'filtres',
      label: n == 0 ? null : t.recFiltresActifs(n),
      child: court || texteAgrandi(context)
          ? IconButton(tooltip: t.recFiltres, color: encre, icon: const Icon(LucideIcons.slidersHorizontal), onPressed: ouvrir)
          : TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: Theme.of(context).textTheme.titleMedium),
              icon: const Icon(LucideIcons.slidersHorizontal, size: 24),
              label: Text(t.recFiltres),
              onPressed: ouvrir,
            ),
    );
  }
}

// Les filtres actifs en mots soulignés, sous la recherche : toucher un mot le retire.
class FiltresActifs extends StatelessWidget {
  const FiltresActifs(this.f, {super.key, required this.onChange});

  final Filtres f;
  final void Function(Filtres) onChange;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(decoration: TextDecoration.underline, decorationThickness: 2);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
      child: Wrap(
        spacing: 18,
        children: [
          for (final p in f.puces)
            Tooltip(
              message: context.t.recRetirerFiltre(p.label),
              excludeFromSemantics: true,
              child: Semantics(
                key: ValueKey('filtre-actif-${p.cle}'),
                identifier: 'filtre-actif-${p.cle}',
                button: true,
                label: context.t.recRetirerFiltre(p.label),
                excludeSemantics: true,
                onTap: () => _retirer(p),
                child: InkWell(
                  onTap: () => _retirer(p),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        Flexible(child: Text(p.label, style: style)),
                        const Icon(LucideIcons.x, size: 22),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _retirer(Puce p) => onChange(f.copie()..puces.firstWhere((q) => q.cle == p.cle).retirer());
}

// La porte de Découvrir : une bande d'encre d'où dépassent deux cocottes.
class BandeDecouvrir extends StatelessWidget {
  const BandeDecouvrir(this.recettes, {super.key, required this.onTap});

  final List<Json> recettes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (fond, texte) = BandeEncre.couleurs(context);
    // les dernières du catalogue : celles que la liste ne montre pas en premier
    final ids = [for (final r in recettes.reversed.take(2)) r['id'] as String];
    return Semantics(
      identifier: 'decouvrir',
      button: true,
      child: Material(
        color: fond,
        clipBehavior: Clip.hardEdge,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              if (!texteAgrandi(context))
                for (final (i, id) in ids.indexed)
                  Positioned(right: i == 0 ? 0 : 76, top: i == 0 ? 3 : -5, child: CocotteRecette(id, largeur: i == 0 ? 96 : 84, angle: i == 0 ? -18 : 20)),
              Container(
                constraints: const BoxConstraints(minHeight: 66, minWidth: double.infinity),
                padding: EdgeInsets.fromLTRB(20, 8, texteAgrandi(context) ? 20 : 164, 10),
                alignment: Alignment.centerLeft,
                child: Text(context.t.recDecouvrirDesRecettes, textScaler: echelleTitre(context), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 22, height: 1, color: texte)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Rien trouvé : une grande cocotte vide qui dit pourquoi, et de quoi repartir.
class RienTrouve extends StatelessWidget {
  const RienTrouve({super.key, required this.texte, required this.action, required this.onAction, this.onDecouvrir});

  final String texte, action;
  final VoidCallback onAction;
  final VoidCallback? onDecouvrir;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final grand = texteAgrandi(context);
    final style = theme.textTheme.titleMedium?.copyWith(height: 1.2);
    return ColoredBox(
      color: Teinte.pois.de(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (grand) Text(texte, style: style),
            LayoutBuilder(
              builder: (_, c) {
                // la cocotte touche presque les bords ; ses anses débordent des marges
                final l = grand ? 200.0 : (c.maxWidth + 32).clamp(0.0, 380.0);
                return SizedBox(
                  height: Cocotte.hauteur(l),
                  child: OverflowBox(
                    minWidth: 0,
                    maxWidth: l,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Cocotte(email: Email.cobalt, largeur: l, angle: -20),
                        // le rond crème est clair même en sombre : le texte y reste à l'encre
                        if (!grand) SizedBox(width: l * .46, child: Text(texte, textAlign: TextAlign.center, style: style?.copyWith(color: encre))),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            Semantics(identifier: 'recherche-reprendre', child: FilledButton(onPressed: onAction, child: Text(action))),
            if (onDecouvrir != null) Semantics(identifier: 'decouvrir', child: TextButton(style: TextButton.styleFrom(minimumSize: const Size(64, 56), textStyle: theme.textTheme.titleLarge?.copyWith(fontSize: 19)), onPressed: onDecouvrir, child: Text(context.t.recDecouvrirDesRecettes))),
          ],
        ),
      ),
    );
  }
}
