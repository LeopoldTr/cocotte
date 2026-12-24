import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/grand_champ.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'allergies_page.dart';
import 'gouts.dart';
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

// Un titre dans une bande du profil : « Jamais dans son assiette ».
class TitreRond extends StatelessWidget {
  const TitreRond(this.texte, {super.key});

  final String texte;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 2),
    child: Semantics(container: true, header: true, child: Text(texte, textScaler: echelleTitre(context), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: 23))),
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
