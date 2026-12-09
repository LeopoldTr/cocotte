import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../core/pictos.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'repli.dart';

// Une tuile d'article : quantité de rayon (agrégée) par défaut, ou quantité propre à une recette quand `quantite` est fourni.
class LigneCourse extends StatelessWidget {
  const LigneCourse({
    super.key,
    required this.c,
    required this.coche,
    required this.cout,
    required this.onChanged,
    this.quantite,
    this.par,
    this.diff,
    this.horsLigne = false,
    this.onReessayer,
    this.placard = false,
    this.onRepasser,
    this.pied,
    this.dessous,
  });

  final Json c;
  final bool coche;
  final num cout;
  final ValueChanged<bool> onChanged;
  final String? quantite;
  final String? par;
  final String? diff;
  final bool horsLigne;
  final VoidCallback? onReessayer;
  // true pour un article de placard remonté dans la liste parce qu'il est marqué « à acheter »
  final bool placard;
  final VoidCallback? onRepasser;
  // dans la ligne, sous la quantité : la date à partir de laquelle l'acheter
  final Widget? pied;
  // sous la ligne, hors de la zone qui coche : un bouton dans la ligne volerait le tap (la date de péremption)
  final Widget? dessous;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final verif = (c['verifier'] as List? ?? const []).isNotEmpty;
    final sousTitre = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (placard) Text(t.couPlacard, style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.primary)),
        // en vue par recette, l'article n'est pas acheté à ce prix-là (conditionnement, prorata trompeur) : pas de coût par ligne
        Text(
          quantite ??
              '${c['surplus'] == true ? '${c['achat']} · ${t.couIlEnFaut((c['besoin'] as String).replaceAll(RegExp(r' \(.*\)'), ''))}' : c['achat']} · ${euros(cout)}',
        ),
        if (diff != null) Text(diff!, style: TextStyle(color: theme.colorScheme.tertiary)),
        if (par != null) Text(t.couCochePar(par!)),
        if (horsLigne)
          Row(
            children: [
              Icon(LucideIcons.cloudOff, size: 14, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 4),
              Expanded(child: Text(t.couHorsLigneSync, style: theme.textTheme.bodySmall)),
              TextButton(onPressed: onReessayer, child: Text(t.semReessayer)),
            ],
          ),
        if (verif) Alerte(t.couEtiquette, icone: LucideIcons.triangleAlert, precaution: true),
        ?pied,
      ],
    );
    final titre = Text(c['nom'], style: coche ? const TextStyle(decoration: TextDecoration.lineThrough) : null);
    // un article de placard garde une action séparée (« J'en ai déjà ») à côté de la case : la coller au texte la rendait illisible
    // et un ActionChip dans la zone qui coche toute la ligne volait le tap (cf. retour vérif UI).
    final id = 'article-${repere(c['nom'])}';
    if (placard) {
      return Semantics(
        key: ValueKey(id),
        identifier: id,
        child: ListTile(
        onTap: () => onChanged(!coche),
        leading: FoodIcon(c['nom'], size: 48),
        title: titre,
        subtitle: sousTitre,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              key: ValueKey('deja-${repere(c['nom'])}'),
              identifier: 'deja-${repere(c['nom'])}',
              child: IconButton(tooltip: t.couJenAiDeja, icon: const Icon(LucideIcons.refrigerator), onPressed: onRepasser),
            ),
            Checkbox(value: coche, onChanged: (v) => onChanged(v ?? false)),
          ],
        ),
        ),
      );
    }
    final ligne = Semantics(
      key: ValueKey(id),
      identifier: id,
      child: CheckboxListTile(
        controlAffinity: ListTileControlAffinity.trailing,
        value: coche,
        onChanged: (v) => onChanged(v ?? false),
        title: titre,
        subtitle: sousTitre,
        secondary: FoodIcon(c['nom'], size: 48),
      ),
    );
    if (dessous == null) return ligne;
    // aligné sur le texte de la ligne : marge 16, icône 48, écart 16
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [ligne, Padding(padding: const EdgeInsets.fromLTRB(80, 0, 16, 8), child: dessous)],
    );
  }
}

// Un article ajouté à la main : coché, il passe barré dans le panier et ne se supprime plus.
class LigneAjout extends StatelessWidget {
  const LigneAjout(this.a, {super.key, required this.coche, required this.onCocher, this.onSupprimer});

  final Json a;
  final bool coche;
  final VoidCallback onCocher;
  final VoidCallback? onSupprimer;

  @override
  Widget build(BuildContext context) => Semantics(
    key: ValueKey('article-${repere(a['nom'])}'),
    identifier: 'article-${repere(a['nom'])}',
    child: CheckboxListTile(
      controlAffinity: ListTileControlAffinity.trailing,
      value: coche,
      onChanged: (_) => onCocher(),
      title: Text(a['nom'], style: coche ? const TextStyle(decoration: TextDecoration.lineThrough) : null),
      subtitle: !coche && a['par'] != null ? Text(context.t.couAjoutePar(a['par'] as String)) : null,
      secondary: onSupprimer == null ? null : IconButton(tooltip: context.t.couSupprimerNom(a['nom'] as String), icon: const Icon(LucideIcons.x), onPressed: onSupprimer),
    ),
  );
}

// Le placard : chaque ligne bascule « J'en ai » / « À acheter » d'un coup, TalkBack annonce le nom avec l'état.
class PlacardCard extends StatelessWidget {
  const PlacardCard({super.key, required this.placard, required this.acheter, required this.verifier, required this.cout, required this.onChanged});

  final List<Json> placard;
  final bool Function(Json) acheter;
  final Widget? Function(Json) verifier;
  final num Function(Json) cout;
  final void Function(Json, bool) onChanged;

  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      leading: Semantics(identifier: 'placard', child: const PictoImage(Picto.placard)),
      shape: const Border(),
      title: Text(context.t.couPlacardVerifie),
      children: [
        for (final p in placard)
          Semantics(
            key: ValueKey('placard-${repere(p['nom'])}'),
            identifier: 'placard-${repere(p['nom'])}',
            child: SwitchListTile(
            title: Text(p['nom']),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text((p['quantite'] ?? p['achat']) as String),
                if (acheter(p) && p['achat'] != null) Text('${p['achat']} · ${euros(cout(p))}'),
                ?verifier(p),
                Text(acheter(p) ? context.t.couAAcheter : context.t.couJenAi, style: Theme.of(context).textTheme.labelMedium),
              ],
            ),
            value: acheter(p),
            onChanged: (v) => onChanged(p, v),
          ),
          ),
      ],
    ),
  );
}

// Une section (rayon ou recette) : titrée, repliée dès que tous ses articles sont partis.
class GroupeCourses extends StatelessWidget {
  const GroupeCourses({super.key, required this.repliKey, required this.titre, required this.replie, required this.items, this.identifiant});

  final GlobalKey repliKey;
  final String titre;
  final bool replie;
  final String? identifiant;
  final List<({GlobalKey key, bool replie, Widget child})> items;

  @override
  Widget build(BuildContext context) => Repli(
    key: repliKey,
    replie: replie,
    child: Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Semantics(header: true, identifier: identifiant, child: Text(titre, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Theme.of(context).colorScheme.primary))),
          ),
          for (final it in items) Repli(key: it.key, replie: it.replie, child: it.child),
        ],
      ),
    ),
  );
}
