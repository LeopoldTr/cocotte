import 'package:material_ui/material_ui.dart';

import '../core/bande.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';

// Une page ouverte depuis Foyer : le titre et un dessin sur la couleur de la bande qu'on a touchée, puis des bandes d'un bord à l'autre.
class PageFoyer extends StatelessWidget {
  const PageFoyer({super.key, required this.titre, required this.fond, this.texte, this.dessin, required this.enfants});

  final String titre;
  final Teinte fond;
  final String? texte;
  // posé à droite du titre, il peut déborder du bord
  final Widget? dessin;
  final List<Widget> enfants;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final couleur = fond.de(context);
    return Scaffold(
      appBar: AppBar(backgroundColor: couleur),
      body: ListView(
        padding: sousLaBarre(context, EdgeInsets.zero),
        children: [
          ColoredBox(
            color: couleur,
            child: ClipRect(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  if (dessin != null) Positioned(right: -14, bottom: -10, child: dessin!),
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, 4, dessin == null ? 20 : 124, 18),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: dessin == null ? 0 : 68),
                      child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(container: true, header: true, namesRoute: true, child: Text(titre, textScaler: echelleTitre(context), style: theme.textTheme.displaySmall)),
                        if (texte != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(texte!, style: theme.textTheme.bodyLarge)),
                      ],
                    ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ...enfants,
        ],
      ),
    );
  }
}

Future<void> ouvrirPage(BuildContext context, Widget Function(BuildContext) page) {
  final s = AppScope.of(context);
  return Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AppScope(state: s, child: Builder(builder: page))));
}

// Une action ou une information d'une page du foyer : quelques mots ronds, un détail dessous, un trait épais entre deux.
class LigneFoyer extends StatelessWidget {
  const LigneFoyer(this.titre, {super.key, this.id, this.detail, this.avant, this.apres, this.onTap, this.trait = true, this.lecture = false});

  final String titre;
  final String? id, detail;
  final Widget? avant, apres;
  final VoidCallback? onTap;
  final bool trait;
  // une phrase à lire plutôt qu'un nom ou une action
  final bool lecture;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final encre = theme.colorScheme.onSurface;
    final contenu = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: DecoratedBox(
        decoration: BoxDecoration(border: trait ? Border(bottom: BorderSide(color: encre.withValues(alpha: .12), width: 3)) : null),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                if (avant != null) ...[avant!, const SizedBox(width: 14)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(titre, textScaler: lecture ? null : echelleTitre(context), style: lecture ? theme.textTheme.titleMedium : theme.textTheme.titleLarge),
                      if (detail != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(detail!, style: theme.textTheme.bodyMedium)),
                    ],
                  ),
                ),
                ?apres,
              ],
            ),
          ),
        ),
      ),
    );
    if (onTap == null) return apres == null ? MergeSemantics(child: contenu) : contenu;
    return Semantics(
      identifier: id,
      button: true,
      child: Material(type: MaterialType.transparency, child: InkWell(onTap: onTap, child: contenu)),
    );
  }
}

// Un titre au-dessus de ce qu'on règle, dans une bande de sa couleur.
class BandeReglage extends StatelessWidget {
  const BandeReglage(this.titre, {super.key, this.fond, required this.enfants});

  final String titre;
  final Teinte? fond;
  final List<Widget> enfants;

  @override
  Widget build(BuildContext context) => Bande(
    couleur: fond?.de(context) ?? Theme.of(context).colorScheme.surface,
    marge: const EdgeInsets.fromLTRB(20, 14, 20, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(container: true, header: true, child: Text(titre, textScaler: echelleTitre(context), style: Theme.of(context).textTheme.headlineSmall)),
        ...enfants,
      ],
    ),
  );
}
