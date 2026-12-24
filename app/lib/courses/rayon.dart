import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/icones.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'repli.dart';

typedef LigneRayon = ({Key cle, bool replie, Widget child});

// Un rayon, ou une recette, sur sa bande : ce qui reste à prendre, puis ce qui est déjà dans le panier, en dessins, déplié d'un toucher.
class BandeRayon extends StatelessWidget {
  const BandeRayon({super.key, required this.titre, String? nom, required this.teinte, required this.lignes, required this.pris, required this.nomsPris, required this.ouvert, required this.onOuvrir, this.aide, this.identifiant}) : nom = nom ?? titre;

  // titre sert aux identifiants, nom s'affiche dans la langue du téléphone
  final String titre, nom;
  final Teinte teinte;
  final List<LigneRayon> lignes, pris;
  final List<String> nomsPris;
  final bool ouvert;
  final VoidCallback onOuvrir;
  final String? aide, identifiant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: teinte.de(context),
      child: Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Semantics(container: true, header: true, identifier: identifiant, child: Text(nom, textScaler: echelleTitre(context), style: theme.textTheme.headlineSmall)),
            ),
            if (aide != null) Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 4), child: Text(aide!, style: theme.textTheme.bodyMedium)),
            for (final l in lignes) Repli(key: l.cle, replie: l.replie, child: l.child),
            if (pris.isNotEmpty) DessinsADeplier(
                key: ValueKey('pris-${repere(titre)}'),
                identifier: 'pris-${repere(titre)}',
                noms: nomsPris,
                texte: context.t.couDejaPris(pris.length),
                ouvert: ouvert,
                onTap: onOuvrir,
              ),
            if (ouvert)
              for (final l in pris) KeyedSubtree(key: l.cle, child: l.child),
          ],
        ),
      ),
    );
  }
}

// Des articles repliés sur une ligne : leurs dessins qui se chevauchent et leur nombre.
class DessinsADeplier extends StatelessWidget {
  const DessinsADeplier({super.key, required this.identifier, required this.noms, required this.texte, required this.ouvert, required this.onTap});

  final String identifier, texte;
  final List<String> noms;
  final bool ouvert;
  final VoidCallback onTap;

  static const _pas = 38.0;

  @override
  Widget build(BuildContext context) {
    final place = MediaQuery.textScalerOf(context).scale(10) > 13 ? 2 : 4;
    final montres = noms.take(place).toList();
    return MergeSemantics(
      child: Semantics(
        key: ValueKey(identifier),
        identifier: identifier,
        button: true,
        expanded: ouvert,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 20, 2),
            child: Row(
              children: [
                SizedBox(
                  width: _pas * (montres.length - 1) + 46,
                  height: 52,
                  child: Stack(children: [for (final (i, n) in montres.indexed) Positioned(left: _pas * i, top: 3, child: FoodIcon(n, size: 46))]),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(texte, style: Theme.of(context).textTheme.titleSmall)),
                Icon(ouvert ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
