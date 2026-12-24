import 'package:lucide_icons_flutter/lucide_icons_600.dart';
import 'package:material_ui/material_ui.dart';

import '../core/icones.dart';
import '../core/mots.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';

// Un article sur la bande de son rayon : son dessin, son nom, sa quantité en grosses lettres et un rond à cocher. Toute la ligne se touche.
class LigneArticle extends StatelessWidget {
  const LigneArticle({
    super.key,
    required this.nom,
    required this.coche,
    required this.onTap,
    this.quantite = '',
    this.attente,
    this.details = const [],
    this.verifier = const [],
    this.tete,
    this.dessous = const [],
  });

  final String nom, quantite;
  final bool coche;
  final VoidCallback onTap;
  // coché sans réseau : à la place du prix, sur une ligne au plus
  final String? attente;
  // ce qui se lit en petit sous le nom : prix, besoin, qui l'a coché
  final List<String> details;
  // les allergènes à chercher sur l'étiquette
  final List<String> verifier;
  // à la place du dessin de l'article
  final Widget? tete;
  // hors de la zone qui coche : un bouton dans la ligne volerait le toucher
  final List<Widget> dessous;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final id = 'article-${repere(nom)}';
    final barre = coche ? TextDecoration.lineThrough : null;
    // « 3 × 300 g » tient à droite ; « 2 boîtes de 400 g », ou un texte agrandi, passe sous le nom
    final aDroite = quantite.length <= 9 && MediaQuery.textScalerOf(context).scale(10) <= 13;
    final qte = Text(quantite, textScaler: echelleTitre(context), style: theme.textTheme.titleLarge);
    final ligne = MergeSemantics(
      child: Semantics(
        key: ValueKey(id),
        identifier: id,
        checked: coche,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: EdgeInsets.only(left: tete == null ? 14 : 0, right: 14),
              child: Row(
                children: [
                  if (tete == null) FoodIcon(nom, size: 56),
                  SizedBox(width: tete == null ? 12 : 4),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // « 5 % » ne se coupe pas
                          Text(nom.replaceAll(' %', '\u00a0%'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, height: 1.15, decoration: barre)),
                          if (!aDroite && quantite.isNotEmpty) qte,
                          if (verifier.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Semantics(label: t.couEtiquetteLu(verifier.join(', ')), excludeSemantics: true, child: Mention(t.couEtiquetteDe(verifier.join(', ')))),
                            ),
                          if (attente != null) Text(attente!, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium?.copyWith(height: 1.2)),
                          for (final d in details) Text(d, style: theme.textTheme.bodyMedium?.copyWith(height: 1.2)),
                        ],
                      ),
                    ),
                  ),
                  if (aDroite) Padding(padding: const EdgeInsets.only(left: 8), child: qte),
                  const SizedBox(width: 14),
                  RondACocher(coche),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final article = tete == null ? ligne : Row(children: [Padding(padding: const EdgeInsets.only(left: 14), child: SizedBox(width: 56, child: Center(child: tete))), Expanded(child: ligne)]);
    if (dessous.isEmpty) return article;
    // aligné sur le nom : marge 14, dessin 56, écart 12
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        article,
        Padding(
          padding: const EdgeInsets.fromLTRB(82, 0, 14, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: dessous),
        ),
      ],
    );
  }
}

// Le rond d'un article, plein quand il est pris ; son état se lit sur la ligne entière
class RondACocher extends StatelessWidget {
  const RondACocher(this.coche, {super.key});

  final bool coche;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 38,
      height: 38,
      decoration: ShapeDecoration(color: coche ? scheme.onSurface : Colors.transparent, shape: CircleBorder(side: BorderSide(color: scheme.onSurface, width: 3))),
      child: coche ? Icon(LucideIcons600.check, size: 24, color: scheme.surface) : null,
    );
  }
}
