import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/cocotte.dart';
import '../core/grand_champ.dart';
import '../core/icones.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'membres.dart';

// Des aliments qu'une personne aime ou évite, un par ligne avec son dessin ; sans onRetirer, la liste se lit seulement.
class ListeGouts extends StatelessWidget {
  const ListeGouts(this.valeurs, {super.key, this.onRetirer, this.correspondances = false});

  final List<String> valeurs;
  final ValueChanged<String>? onRetirer;
  // sous chaque terme, ce qu'il attrape dans le catalogue
  final bool correspondances;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [for (final v in valeurs) _Gout(v, key: ValueKey(v), detail: correspondances, onRetirer: onRetirer == null ? null : () => onRetirer!(v))],
  );
}

class _Gout extends StatelessWidget {
  const _Gout(this.terme, {super.key, required this.detail, required this.onRetirer});

  final String terme;
  final bool detail;
  final VoidCallback? onRetirer;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final t = context.t;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      // « champignons » attrape-t-il le shiitaké ? Sans réseau ou en attendant la réponse, le terme seul.
      child: FutureBuilder(
        future: s.correspondances(terme),
        builder: (context, reponse) {
          final articles = reponse.data;
          // « carottes » n'est pas au catalogue, « carotte » si : son dessin vient de ce que le terme attrape
          final dessine = s.icones.containsKey(terme) ? terme : articles?.where(s.icones.containsKey).firstOrNull ?? terme;
          return Row(
            children: [
              FoodIcon(dessine, size: 48),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(terme, style: theme.textTheme.titleMedium?.copyWith(fontSize: 18, height: 1.15)),
                    if (detail && articles != null)
                      Text(
                        articles.isEmpty
                            ? t.listeAucuneCorrespondance
                            : articles.length > 8
                            ? t.listeDansCatalogueEtAutres(articles.take(8).join(', '), articles.length - 8)
                            : t.listeDansCatalogue(articles.join(', ')),
                        style: theme.textTheme.bodyMedium,
                      ),
                  ],
                ),
                ),
              ),
              if (onRetirer != null) IconButton(tooltip: t.listeRetirer(terme), color: theme.colorScheme.onSurface, icon: const Icon(LucideIcons.x, size: 26), onPressed: onRetirer),
            ],
          );
        },
      ),
    );
  }
}

// « + Ajouter un goût » : une action posée sur la bande, sans bouton autour.
class BoutonPlus extends StatelessWidget {
  const BoutonPlus(this.texte, {super.key, this.id, required this.onTap});

  final String texte;
  final String? id;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      identifier: id,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.plus, size: 28),
              const SizedBox(width: 8),
              Flexible(child: Text(texte, textScaler: echelleTitre(context), style: theme.textTheme.titleLarge)),
            ],
          ),
        ),
      ),
    );
  }
}

// Un aliment, et ce que la personne en pense : jamais, plutôt pas, ou elle l'adore.
Future<void> ajouterGout(BuildContext context, Json m) async {
  final s = AppScope.of(context);
  final gout = await Navigator.of(context).push<(String, String)>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => _NouveauGout(m['nom'])));
  if (gout == null || !context.mounted) return;
  final (cle, terme) = gout;
  final deja = List<String>.from(preferencesDe(s.membre(m['id']) ?? m)[cle]);
  if (deja.contains(terme)) return;
  await run(context, () => s.modifierMembre(m['id'], {
    'preferences': {cle: [...deja, terme]},
  }));
}

class _NouveauGout extends StatefulWidget {
  const _NouveauGout(this.nom);

  final String nom;

  @override
  State<_NouveauGout> createState() => _NouveauGoutState();
}

class _NouveauGoutState extends State<_NouveauGout> {
  final terme = TextEditingController();
  String cle = 'exclus';
  String? erreur;

  @override
  void dispose() {
    terme.dispose();
    super.dispose();
  }

  void _valider() {
    final v = terme.text.trim();
    if (v.isEmpty) return setState(() => erreur = context.t.champVide);
    Navigator.pop(context, (cle, v));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return PageQuestion(
      titre: t.foyGoutTitre(widget.nom),
      fond: Teinte.pois,
      cocotte: const Cocotte(email: Email.framboise, largeur: 178, angle: -30, contenu: IngredientsDessines(['carrot', 'white-button-mushroom', 'spinach'])),
      enfants: [
        GrandChamp(
          controller: terme,
          label: t.foyGoutChamp,
          id: 'champ-gout',
          erreur: erreur,
          indice: t.foyGoutChamp,
          majuscules: TextCapitalization.none,
          onChanged: (_) => erreur == null ? null : setState(() => erreur = null),
          onSubmitted: (_) => _valider(),
        ),
        const SizedBox(height: 12),
        ChoixMots<String>(
          [(valeur: 'exclus', texte: t.foyGoutJamais, id: 'gout-jamais', lu: null), (valeur: 'a_eviter', texte: t.foyGoutPlutotPas, id: 'gout-plutot-pas', lu: null), (valeur: 'aime', texte: t.foyGoutAdore, id: 'gout-adore', lu: null)],
          choisis: {cle},
          onChoisir: (v) => setState(() => cle = v),
        ),
      ],
      action: Semantics(identifier: 'gout-ajouter', child: FilledButton(onPressed: _valider, child: Text(t.ajouter))),
    );
  }
}
