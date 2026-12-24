import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'membres.dart';

// Ce que la personne ne peut pas manger : régime, allergies, refus. Modifiable pour soi et pour les personnes sans téléphone.
class RegimeAllergies extends StatelessWidget {
  const RegimeAllergies(this.m, {super.key, this.explication = true});

  final Json m;
  // le questionnaire l'explique une fois pour toutes les personnes
  final bool explication;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final p = profilDe(m);
    final choisis = List<String>.from(p['allergenes']);
    final modifiable = m['modifiable'] == true;
    void changer(Json c) => run(context, () => s.modifierMembre(m['id'], c));
    final aide = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // référentiel jamais lu (premier lancement hors ligne) : pas de choix à proposer
        if (s.referentiel.regimes.isNotEmpty) ...[
          SousTitre(context.t.champRegime),
          SegmentedButton<String>(
            segments: [for (final MapEntry(:key, value: r) in s.referentiel.regimes.entries) ButtonSegment(value: key, label: Text(r.court), tooltip: r.aide)],
            selected: {p['regime']},
            onSelectionChanged: modifiable
                ? (v) => changer({
                    'profil': {'regime': v.first},
                  })
                : null,
          ),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(context.t.champSansPorc),
          value: p['sans_porc'] == true,
          onChanged: modifiable
              ? (v) => changer({
                  'profil': {'sans_porc': v},
                })
              : null,
        ),
        if (s.referentiel.allergenes.isNotEmpty) ...[
          SousTitre(context.t.champAllergies),
          if (explication) ...[
            Text(context.t.champAllergiesAide, style: aide),
            const SizedBox(height: 8),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final MapEntry(:key, :value) in s.referentiel.allergenes.entries)
                // une case dans les deux états plutôt que la coche ajoutée : la puce garde sa largeur, les suivantes ne bougent pas
                Semantics(
                  key: ValueKey('allergie-${repere(m['nom'])}-$key'),
                  identifier: 'allergie-${repere(m['nom'])}-$key',
                  child: FilterChip(
                    showCheckmark: false,
                    avatar: Icon(choisis.contains(key) ? LucideIcons.squareCheck : LucideIcons.square),
                    label: Text(majuscule(value)),
                    selected: choisis.contains(key),
                    onSelected: modifiable
                        ? (oui) => changer({
                            'profil': {
                              'allergenes': oui ? [...choisis, key] : [...choisis.where((a) => a != key)],
                            },
                          })
                        : null,
                  ),
                ),
            ],
          ),
        ],
        SousTitre(context.t.champNeMangePas),
        Text(context.t.champNeMangePasAide, style: aide),
        const SizedBox(height: 8),
        Liste(
          List<String>.from(preferencesDe(m)['exclus']),
          titre: context.t.champNomNeMangePas(m['nom']),
          correspondances: true,
          onChanged: modifiable
              ? (l) => changer({
                  'preferences': {'exclus': l},
                })
              : null,
        ),
      ],
    );
  }
}

class SousTitre extends StatelessWidget {
  const SousTitre(this.texte, {super.key});

  final String texte;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Semantics(header: true, child: Text(texte, style: Theme.of(context).textTheme.titleSmall)),
  );
}

// Une liste libre en puces (ingrédients, matériel) ; sans onChanged, elle se lit seulement.
class Liste extends StatelessWidget {
  const Liste(this.valeurs, {super.key, required this.titre, this.onChanged, this.hint, this.correspondances = false});

  final List<String> valeurs;
  final String titre;
  // sans indication, l'exemple par défaut
  final String? hint;
  final void Function(List<String> valeurs)? onChanged;
  // sous chaque terme, ce qu'il attrape dans le catalogue
  final bool correspondances;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    if (onChanged == null && valeurs.isEmpty) {
      return Text(context.t.listeRienIndique, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant));
    }
    // en lecture seule, une simple puce : une InputChip sans action se lit « bouton, désactivé »
    Widget puce(String v) => onChanged == null
        ? Chip(label: Text(v))
        : InputChip(label: Text(v), deleteButtonTooltipMessage: context.t.listeRetirer(v), onDeleted: () => onChanged([...valeurs.where((x) => x != v)]));
    final ajouter = onChanged == null
        ? null
        : ActionChip(
            avatar: const Icon(LucideIcons.plus, size: 18),
            label: Text(context.t.ajouter),
            tooltip: context.t.listeAjouterA(titre),
            onPressed: () async {
              final controller = TextEditingController();
              final value = await showDialog<String>(
                context: context,
                builder: (context) => AlertDialog(
                  title: Text(titre),
                  content: TextField(
                    controller: controller,
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (v) => Navigator.pop(context, v.trim()),
                    decoration: InputDecoration(labelText: context.t.nom, hintText: hint ?? context.t.listeHint),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t.annuler)),
                    FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: Text(context.t.ajouter)),
                  ],
                ),
              );
              if (value != null && value.isNotEmpty && !valeurs.contains(value)) onChanged([...valeurs, value]);
            },
          );
    if (correspondances) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final v in valeurs) ...[puce(v), _Correspondance(v, key: ValueKey(v))],
          ?ajouter,
        ],
      );
    }
    return Wrap(spacing: 8, runSpacing: 8, children: [for (final v in valeurs) puce(v), ?ajouter]);
  }
}

// « champignons » attrape-t-il le shiitaké ? Sans réseau ou en attendant la réponse, la puce seule.
class _Correspondance extends StatelessWidget {
  const _Correspondance(this.terme, {super.key});

  final String terme;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder(
      future: AppScope.of(context).correspondances(terme),
      builder: (context, reponse) => switch (reponse.data) {
        null => const SizedBox.shrink(),
        final articles => Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 0, 8),
          child: Text(
            articles.isEmpty
                ? context.t.listeAucuneCorrespondance
                : articles.length > 8
                ? context.t.listeDansCatalogueEtAutres(articles.take(8).join(', '), articles.length - 8)
                : context.t.listeDansCatalogue(articles.join(', ')),
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      },
    );
  }
}
