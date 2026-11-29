import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'habitudes.dart';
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

// Les 14 repas de la semaine d'une personne : ceux que la session prépare, à manger à la maison ou à emporter ; les jours off du foyer se lisent sans se changer.
class GrilleRepas extends StatelessWidget {
  const GrilleRepas(this.m, {super.key});

  final Json m;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final p = profilDe(m);
    final repas = List<String?>.from(p['repas']);
    final modifiable = m['modifiable'] == true;
    final off = joursOffDe(s.reglages);
    void changer(Json c) => run(context, () => s.modifierMembre(m['id'], c));
    String jour(int j) => '${jours[j][0].toUpperCase()}${jours[j].substring(1)}';

    Widget repasDu(int i) {
      final v = repas[i];
      final libre = off.contains(i ~/ 2 + 1);
      final modifiable = m['modifiable'] == true && !libre;
      final (texte, fond, encre) = switch (v) {
        _ when libre => (context.t.grilleJourOff, scheme.surfaceContainer, scheme.onSurfaceVariant),
        'maison' => (context.t.grilleMaison, scheme.secondaryContainer, scheme.onSecondaryContainer),
        'emporter' => (context.t.grilleEmporter, scheme.tertiaryContainer, scheme.onTertiaryContainer),
        _ => ('—', scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
      };
      // Maison → À emporter → pas concerné → Maison
      void suivant() => changer({
        'profil': {
          'repas': [...repas]
            ..[i] = switch (v) {
              'maison' => 'emporter',
              'emporter' => null,
              _ => 'maison',
            },
        },
      });
      // TableCell : sans lui, Table place la zone de TalkBack d'une case décalée de la largeur des jours
      return TableCell(
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Semantics(
            button: modifiable,
            label: context.t.grilleLibelle(jour(i ~/ 2), i.isOdd ? context.t.momentSoir : context.t.momentMidi),
            value: libre ? context.t.grilleJourOffValeur : (v == null ? context.t.grillePasConcerne : texte),
            onTap: modifiable ? suivant : null,
            excludeSemantics: true,
            child: Material(
              color: fond,
              borderRadius: Arrondi.petit,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: modifiable ? suivant : null,
                // en très grand texte, le mot rétrécit juste assez pour tenir dans la case plutôt que de s'y couper
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(texte, style: theme.textTheme.labelLarge?.copyWith(color: encre)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // des boutons radio plutôt que des puces : en grand texte, le libellé passe à la ligne au lieu d'être coupé
        RadioGroup<String>(
          // une grille réglée case par case ne correspond à aucun préréglage
          groupValue: [
            for (final MapEntry(:key, :value) in prereglages.entries)
              if (listEquals(repas, value)) key,
          ].firstOrNull,
          onChanged: (nom) => changer({
            'profil': {'repas': prereglages[nom]},
          }),
          child: Column(
            children: [
              for (final nom in prereglages.keys)
                RadioListTile<String>(value: nom, title: Text(libellePrereglage(context, nom)), enabled: modifiable, contentPadding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Table(
          columnWidths: const {0: IntrinsicColumnWidth()},
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(
              children: [
                const SizedBox(),
                for (final moment in [context.t.momentMidi, context.t.momentSoir])
                  TableCell(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(majuscule(moment), style: theme.textTheme.labelLarge, textAlign: TextAlign.center),
                    ),
                  ),
              ],
            ),
            for (var j = 0; j < 7; j++)
              TableRow(
                children: [
                  Padding(padding: const EdgeInsets.only(right: 12), child: Text(jour(j))),
                  repasDu(j * 2),
                  repasDu(j * 2 + 1),
                ],
              ),
          ],
        ),
        if (modifiable) ...[
          const SizedBox(height: 8),
          Text(
            context.t.grilleAide,
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
        if (repas.contains('emporter'))
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.t.grilleMicroOndes),
            subtitle: Text(context.t.grilleMicroOndesAide),
            value: p['micro_ondes'] == true,
            onChanged: modifiable
                ? (v) => changer({
                    'profil': {'micro_ondes': v},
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
