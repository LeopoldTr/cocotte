import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/grand_champ.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'allergies_page.dart';
import 'gouts.dart';
import 'habitudes.dart';
import 'membres.dart';

// Ce que la personne ne peut pas manger, d'un seul tenant pour l'accueil : régime, allergies, refus. Modifiable pour soi et pour les personnes sans téléphone.
class RegimeAllergies extends StatelessWidget {
  const RegimeAllergies(this.m, {super.key, this.explication = true});

  final Json m;
  // le questionnaire l'explique une fois pour toutes les personnes
  final bool explication;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChoixRegime(m),
        if (s.referentiel.allergenes.isNotEmpty) ...[
          TitreRond(t.champAllergies),
          if (explication) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(t.champAllergiesAide, style: Theme.of(context).textTheme.bodyMedium)),
          GrilleAllergenes(m),
        ],
        TitreRond(t.foyJamais),
        Liste(
          List<String>.from(preferencesDe(m)['exclus']),
          titre: t.champNomNeMangePas(m['nom']),
          onChanged: m['modifiable'] == true
              ? (l) => run(context, () => s.modifierMembre(m['id'], {
                  'preferences': {'exclus': l},
                }))
              : null,
        ),
      ],
    );
  }
}

// « Lina mange » : son régime, et avec ou sans porc.
class ChoixRegime extends StatelessWidget {
  const ChoixRegime(this.m, {super.key});

  final Json m;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final p = profilDe(m);
    final modifiable = m['modifiable'] == true;
    void changer(Json profil) => run(context, () => s.modifierMembre(m['id'], {'profil': profil}));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TitreRond(t.foyMange(m['nom'])),
        // référentiel jamais lu (premier lancement hors ligne) : pas de choix à proposer
        if (s.referentiel.regimes.isNotEmpty)
          ChoixMots<String>(
            [for (final MapEntry(:key, value: r) in s.referentiel.regimes.entries) (valeur: key, texte: r.court.toLowerCase(), id: 'regime-$key', lu: r.aide)],
            choisis: {p['regime'] as String},
            onChoisir: modifiable ? (v) => changer({'regime': v}) : null,
          ),
        ChoixMots<bool>(
          [(valeur: false, texte: t.foyAvecPorc, id: 'porc-avec', lu: null), (valeur: true, texte: t.foySansPorc, id: 'porc-sans', lu: null)],
          choisis: {p['sans_porc'] == true},
          onChoisir: modifiable ? (v) => changer({'sans_porc': v}) : null,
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

// Un titre dans une bande du profil : « Jamais dans son assiette ».
class TitreRond extends StatelessWidget {
  const TitreRond(this.texte, {super.key});

  final String texte;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 2),
    child: Semantics(header: true, child: Text(texte, textScaler: echelleTitre(context), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: 23))),
  );
}

// Une liste d'aliments à compléter ; sans onChanged, elle se lit seulement.
class Liste extends StatelessWidget {
  const Liste(this.valeurs, {super.key, required this.titre, this.onChanged});

  final List<String> valeurs;
  final String titre;
  final void Function(List<String> valeurs)? onChanged;

  Future<void> _ajouter(BuildContext context) async {
    final t = context.t;
    final v = await demander(context, titre: titre, label: t.foyGoutChamp, action: t.ajouter, indice: t.listeHint, idChamp: 'champ-gout', idAction: 'gout-ajouter', fond: Teinte.pois, majuscules: TextCapitalization.none);
    if (v != null && !valeurs.contains(v)) onChanged!([...valeurs, v]);
  }

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    if (onChanged == null && valeurs.isEmpty) return Text(context.t.listeRienIndique, style: Theme.of(context).textTheme.bodyLarge);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListeGouts(valeurs, correspondances: true, onRetirer: onChanged == null ? null : (v) => onChanged([...valeurs.where((x) => x != v)])),
        if (onChanged != null) BoutonPlus(context.t.foyGoutChamp, onTap: () => _ajouter(context)),
      ],
    );
  }
}
