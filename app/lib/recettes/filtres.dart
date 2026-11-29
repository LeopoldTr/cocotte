import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'filtres_feuille.dart';

// le temps de préparation affiché d'une recette : ses étapes bout à bout
num dureeRecette(Json r) => List<Json>.from(r['etapes'] ?? const []).fold<num>(0, (t, e) => t + ((e['min'] as num?) ?? 0));

enum Regime {
  vegetarien,
  vegetalien,
  sansPorc;

  String get label => switch (this) {
    Regime.vegetarien => traduction.recRegVegetarien,
    Regime.vegetalien => traduction.recRegVegetalien,
    Regime.sansPorc => traduction.recRegSansPorc,
  };

  // une recette végétalienne est aussi végétarienne
  bool respecte(Json? e) => switch (this) {
    Regime.vegetarien => e?['vegetarien'] == true || e?['vegetalien'] == true,
    Regime.vegetalien => e?['vegetalien'] == true,
    Regime.sansPorc => e?['sans_porc'] == true,
  };
}

enum DejaFaite {
  toutes,
  oui,
  non;

  String get label => switch (this) {
    DejaFaite.toutes => traduction.recDejaToutes,
    DejaFaite.oui => traduction.recDejaOui,
    DejaFaite.non => traduction.recDejaNon,
  };
}

// Une puce de filtre actif, sous la recherche : la toucher retire ce filtre.
typedef Puce = ({String cle, String label, String? pays, VoidCallback retirer});

// Les filtres de l'onglet Recettes, partagés avec Découvrir : le paquet de cartes suit ce qui est filtré. 0 = sans limite.
class Filtres {
  Set<String> pays = {};
  Set<Regime> regimes = {};
  int prixMax = 0;
  int minutesMax = 0;
  DejaFaite dejaFaite = DejaFaite.toutes;
  bool aimees = false;

  static const prix = [2, 3, 5];
  static const minutes = [30, 45, 60];

  Filtres copie() => Filtres()
    ..pays = {...pays}
    ..regimes = {...regimes}
    ..prixMax = prixMax
    ..minutesMax = minutesMax
    ..dejaFaite = dejaFaite
    ..aimees = aimees;

  bool garde(Json r) {
    final e = r['etiquettes'] as Json?;
    final faite = r['deja_cuisinee'] == true;
    return (pays.isEmpty || pays.contains(r['cuisine'])) &&
        regimes.every((g) => g.respecte(e)) &&
        (minutesMax == 0 || dureeRecette(r) <= minutesMax) &&
        (prixMax == 0 || ((r['cout_portion'] as num?) ?? 0) <= prixMax) &&
        (dejaFaite == DejaFaite.toutes || faite == (dejaFaite == DejaFaite.oui)) &&
        (!aimees || aimeeDuFoyer(r));
  }

  List<Puce> get puces => [
    for (final c in pays.toList()..sort()) (cle: 'pays-${repere(c)}', label: c, pays: c, retirer: () => pays.remove(c)),
    for (final g in Regime.values)
      if (regimes.contains(g)) (cle: 'regime-${g.name}', label: g.label, pays: null, retirer: () => regimes.remove(g)),
    if (prixMax > 0) (cle: 'prix', label: traduction.recPrixMax(prixMax), pays: null, retirer: () => prixMax = 0),
    if (minutesMax > 0) (cle: 'temps', label: traduction.recDureeMax(dureeCourte(minutesMax)), pays: null, retirer: () => minutesMax = 0),
    if (dejaFaite != DejaFaite.toutes)
      (cle: 'deja', label: dejaFaite == DejaFaite.oui ? traduction.recDejaCuisinees : traduction.recJamaisCuisinees, pays: null, retirer: () => dejaFaite = DejaFaite.toutes),
    if (aimees) (cle: 'aimees', label: traduction.recAimees, pays: null, retirer: () => aimees = false),
  ];
}

String dureeCourte(int minutes) => minutes % 60 == 0 ? traduction.recHeures(minutes ~/ 60) : traduction.recMinutes(minutes);

// Le bouton Filtres (avec le nombre de filtres actifs) puis les filtres actifs, chacun retirable d'une touche.
class BarreFiltres extends StatelessWidget {
  const BarreFiltres(this.f, {super.key, required this.recettes, required this.cuisines, required this.onChange});

  final Filtres f;
  // les recettes avant filtres (mais après recherche), pour compter ce que la feuille montrera
  final List<Json> recettes;
  final List<String> cuisines;
  final void Function(Filtres) onChange;

  @override
  Widget build(BuildContext context) {
    final puces = f.puces;
    final t = context.t;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        spacing: 8,
        children: [
          Semantics(
            identifier: 'filtres',
            label: puces.isEmpty ? null : t.recFiltresActifs(puces.length),
            child: OutlinedButton.icon(
              icon: Badge(
                isLabelVisible: puces.isNotEmpty,
                label: Text('${puces.length}'),
                child: const Icon(LucideIcons.slidersHorizontal),
              ),
              label: Text(t.recFiltres),
              onPressed: () async {
                final choisis = await choisirFiltres(context, f, recettes: recettes, cuisines: cuisines);
                if (choisis != null) onChange(choisis);
              },
            ),
          ),
          for (final p in puces)
            Semantics(
              key: ValueKey('filtre-actif-${p.cle}'),
              identifier: 'filtre-actif-${p.cle}',
              child: InputChip(
                avatar: p.pays == null ? null : Drapeau(p.pays, size: 18),
                label: Text(p.label),
                deleteButtonTooltipMessage: t.recRetirerFiltre(p.label),
                // toute la puce retire le filtre, pas seulement la croix : une cible plus grande
                onPressed: () => onChange(f.copie()..puces.firstWhere((q) => q.cle == p.cle).retirer()),
                onDeleted: () => onChange(f.copie()..puces.firstWhere((q) => q.cle == p.cle).retirer()),
              ),
            ),
        ],
      ),
    );
  }
}
