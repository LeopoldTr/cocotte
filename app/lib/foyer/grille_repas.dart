import 'package:flutter/foundation.dart' show listEquals;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/assiette.dart';
import '../core/cocotte.dart';
import '../core/mots.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../semaine/bandes.dart' show texteAgrandi;
import 'habitudes.dart';
import 'membres.dart';

const _fonds = [Teinte.lavande, Teinte.ciel, Teinte.pois, Teinte.radis, Teinte.menthe, Teinte.ciel, Teinte.lavande];

// Les 14 repas de la semaine d'une personne, une bande par jour : à la maison (une cocotte), à emporter (une boîte) ou dehors (une place vide).
// Les jours sans Cocotte du foyer se lisent sans se changer.
class GrilleRepas extends StatefulWidget {
  const GrilleRepas(this.m, {super.key});

  final Json m;

  @override
  State<GrilleRepas> createState() => _GrilleRepasState();
}

class _GrilleRepasState extends State<GrilleRepas> {
  // les jours sans repas tiennent en une ligne tant qu'on ne veut rien y prévoir
  bool _tous = false;

  Json get m => widget.m;
  bool get modifiable => m['modifiable'] == true;

  void _changer(Json profil) => run(context, () => AppScope.of(context).modifierMembre(m['id'], {'profil': profil}));

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final p = profilDe(m);
    final repas = List<String?>.from(p['repas']);
    final off = joursOffDe(AppScope.of(context).reglages);
    final presents = [for (var j = 0; j < 7; j++) if (!off.contains(j + 1)) j];
    // le week-end seulement : un mercredi entier dehors reste à sa place dans la semaine
    final vides = [for (final j in presents) if (!_tous && j >= 5 && repas[j * 2] == null && repas[j * 2 + 1] == null) j];
    final grand = texteAgrandi(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!grand)
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(_colonneJour, 0, 8, 4),
              child: Row(children: [for (final (i, mot) in [t.momentMidi, t.momentSoir].indexed) Expanded(flex: _part(i), child: Text(mot, style: theme.textTheme.titleMedium))]),
            ),
          ),
        for (final j in presents)
          if (!vides.contains(j)) _jour(j, repas, grand),
        if (vides.isNotEmpty) _ligne(t.grilleRienDePrevu(majuscule(_enumerer(vides))), plus: modifiable),
        if (off.isNotEmpty) _ligne(t.grilleSansCocotte(_enumerer([for (final j in off) j - 1]))),
        if (modifiable) _reglages(repas, p),
      ],
    );
  }

  static const _colonneJour = 84.0;

  // « à emporter » est surtout un mot du midi : sa colonne est un peu plus large
  static int _part(int moment) => moment.isEven ? 6 : 5;

  static String _enumerer(List<int> js) {
    final noms = [for (final j in js) jours[j]];
    return noms.length == 1 ? noms.single : traduction.grilleListe(noms.sublist(0, noms.length - 1).join(', '), noms.last);
  }

  Widget _jour(int j, List<String?> repas, bool grand) {
    final nom = Text(majuscule(grand ? jours[j] : joursCourts[j]), textScaler: echelleTitre(context), style: Theme.of(context).textTheme.titleLarge);
    final deux = [for (final i in [j * 2, j * 2 + 1]) Expanded(flex: _part(i), child: _repas(i, repas, grand))];
    return ColoredBox(
      color: _fonds[j].de(context),
      child: grand
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(padding: const EdgeInsets.fromLTRB(20, 10, 20, 0), child: ExcludeSemantics(child: nom)),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: deux)),
              ],
            )
          : Row(
              children: [
                SizedBox(width: _colonneJour, child: Padding(padding: const EdgeInsets.only(left: 20), child: ExcludeSemantics(child: nom))),
                ...deux,
              ],
            ),
    );
  }

  Widget _repas(int i, List<String?> repas, bool grand) {
    final t = context.t;
    final v = repas[i];
    final moment = i.isOdd ? t.momentSoir : t.momentMidi;
    final mot = switch (v) {
      'maison' => t.grilleMaison,
      'emporter' => t.grilleEmporter,
      _ => t.grilleDehors,
    };
    // maison → à emporter → dehors → maison
    void suivant() => _changer({
      'repas': [...repas]
        ..[i] = switch (v) {
          'maison' => 'emporter',
          'emporter' => null,
          _ => 'maison',
        },
    });
    final dessin = SizedBox.square(
      dimension: 52,
      child: Center(
        child: switch (v) {
          'maison' => Cocotte(email: i.isOdd ? Email.sapin : Email.cobalt, largeur: 52, contenu: IngredientsDessines(i.isOdd ? _soir : _midi)),
          'emporter' => const PictoImage(Picto.boite, taille: 48),
          _ => const Assiette.vide(largeur: 40),
        },
      ),
    );
    final texte = Text(grand ? '$moment\n$mot' : mot, textAlign: grand ? TextAlign.center : null, style: Theme.of(context).textTheme.titleSmall?.copyWith(height: 17 / 15));
    return Semantics(
      key: ValueKey('repas-${joursId[i ~/ 2]}-${i.isOdd ? 'soir' : 'midi'}'),
      identifier: 'repas-${joursId[i ~/ 2]}-${i.isOdd ? 'soir' : 'midi'}',
      button: modifiable,
      label: t.grilleLibelle(majuscule(jours[i ~/ 2]), moment),
      value: v == null ? t.grillePasConcerne : mot,
      onTap: modifiable ? suivant : null,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: modifiable ? suivant : null,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: grand ? 8 : 9),
            child: grand ? Column(children: [dessin, texte]) : Row(children: [dessin, const SizedBox(width: 5), Expanded(child: texte)]),
          ),
        ),
      ),
    );
  }

  static const _midi = ['tomato', 'dark-red-kidney-beans-canned', 'red-bell-pepper'];
  static const _soir = ['carrot', 'chickpeas', 'spinach'];

  Widget _ligne(String texte, {bool plus = false}) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 2, 8, 2),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(child: Text(texte, style: Theme.of(context).textTheme.bodyLarge)),
          if (plus)
            Semantics(
              identifier: 'repas-week-end',
              child: IconButton(tooltip: context.t.grillePrevoir, icon: const Icon(LucideIcons.plus, size: 28), onPressed: () => setState(() => _tous = true)),
            ),
        ],
      ),
    ),
  );

  // d'un coup pour toute la semaine, et de quoi réchauffer une boîte
  Widget _reglages(List<String?> repas, Json p) {
    final t = context.t;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.grilleAide, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 14),
          TitreBande(t.grilleDUnCoup),
          ChoixMots<String>(
            [for (final cle in prereglages.keys) (valeur: cle, texte: libellePrereglage(context, cle), id: 'repas-$cle', lu: null)],
            // une semaine réglée repas par repas ne correspond à aucun
            choisis: {
              for (final MapEntry(:key, :value) in prereglages.entries)
                if (listEquals(repas, value)) key,
            },
            onChoisir: (cle) => _changer({'repas': prereglages[cle]}),
          ),
          if (repas.contains('emporter')) ...[
            const SizedBox(height: 14),
            TitreBande(t.grilleMicroOndes),
            ChoixMots<bool>(
              [(valeur: true, texte: t.grilleAvecMicroOndes, id: 'micro-ondes-oui', lu: null), (valeur: false, texte: t.grilleSansMicroOndes, id: 'micro-ondes-non', lu: null)],
              choisis: {p['micro_ondes'] == true},
              onChoisir: (v) => _changer({'micro_ondes': v}),
            ),
          ],
        ],
      ),
    );
  }
}
