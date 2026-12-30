import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/cocotte.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../semaine/bandes.dart' show texteAgrandi;
import 'allergies.dart';
import 'filtres.dart';

// Le fond de chaque recette d'une liste : le sien, ou le suivant quand sa voisine du dessus porte déjà le même.
List<Teinte> teintesDe(List<Json> recettes) {
  final teintes = <Teinte>[];
  for (final r in recettes) {
    final t = couleursDe(r['id'] as String).fond;
    teintes.add(teintes.isNotEmpty && teintes.last == t ? Teinte.values[(t.index + 1) % Teinte.values.length] : t);
  }
  return teintes;
}

// Qui aime ce plat dans le foyer : « Tout le foyer aime », « Camille aime » ; null quand personne ne l'a dit.
String? quiAime(Json r) {
  final t = traduction;
  if (r['avis_foyer'] == 'match') return t.recToutLeFoyerAime;
  final aiment = [for (final a in List<Json>.from(r['avis'] ?? const [])) if (a['avis'] == 'aime') a['membre'] as String];
  if (aiment.isNotEmpty) return t.recAiment(enumerer(aiment), aiment.length);
  return aimeeDuFoyer(r) ? t.recPlatAime : null;
}

// Une recette de la liste : une bande d'un bord à l'autre, sa cocotte coupée par le bord, à droite puis à gauche.
class BandeRecette extends StatelessWidget {
  const BandeRecette(this.r, {super.key, required this.teinte, required this.aGauche, this.choisies = 0, required this.onTap});

  final Json r;
  final Teinte teinte;
  final bool aGauche;
  // les parts déjà choisies pour la semaine à préparer
  final int choisies;
  final VoidCallback onTap;

  static const _pot = 216.0;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final t = context.t;
    final nom = r['nom'] as String;
    final meta = t.recMetaBande(duree(dureeRecette(r)), euros(r['cout_portion'] as num));
    final mentions = mentionsAllergie(s, r);
    final evitee = aEviter(r);
    final aime = quiAime(r);
    final grand = texteAgrandi(context);
    final style = theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600);
    final texte = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Text(nom, textScaler: echelleTitre(context), style: theme.textTheme.headlineSmall?.copyWith(fontSize: 23, height: 1)),
        Text(meta, style: style),
        if (choisies > 0) Text(t.recPartsChoisies(choisies), style: style?.copyWith(fontWeight: FontWeight.w800)),
        for (final m in mentions) Mention(m),
        for (final x in evitee) Text(x, style: style),
        if (aime != null) Text(aime, style: style),
      ],
    );
    final pot = CocotteRecette(r['id'] as String, largeur: _pot, angle: aGauche ? 24 : -18);
    final id = 'bibliotheque-${repere(nom)}';
    return Semantics(
      key: ValueKey(id),
      identifier: id,
      button: true,
      label: [nom, meta, if (choisies > 0) t.recPartsChoisies(choisies), ...mentions, ...evitee, ?aime].join('. '),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: teinte.de(context),
        clipBehavior: Clip.hardEdge,
        child: InkWell(
          onTap: onTap,
          child: grand
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 8), child: texte),
                    // sous le texte, la cocotte garde sa place au bord
                    SizedBox(
                      height: 116,
                      child: OverflowBox(minWidth: 0, maxWidth: _pot, minHeight: 0, maxHeight: double.infinity, alignment: aGauche ? const Alignment(-1, -1) : const Alignment(1, -1), child: pot),
                    ),
                  ],
                )
              : Stack(
                  children: [
                    Positioned(
                      top: 0,
                      bottom: 0,
                      left: aGauche ? -48 : null,
                      right: aGauche ? null : -32,
                      width: _pot,
                      child: OverflowBox(minHeight: 0, maxHeight: double.infinity, child: pot),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 138, minWidth: double.infinity),
                      child: Padding(padding: aGauche ? const EdgeInsets.fromLTRB(172, 12, 10, 12) : const EdgeInsets.fromLTRB(20, 12, 160, 12), child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: texte)),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
