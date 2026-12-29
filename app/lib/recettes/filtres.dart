import '../core/api.dart';
import '../core/icones.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import '../semaine/repas_du_jour.dart' show minuscule;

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
    DejaFaite.toutes => traduction.recPeuImporte,
    DejaFaite.oui => traduction.recDejaOui,
    DejaFaite.non => traduction.recDejaNon,
  };
}

// Un filtre actif, sous la recherche : le toucher le retire.
typedef Puce = ({String cle, String label, void Function() retirer});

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
    for (final c in pays.toList()..sort()) (cle: 'pays-${repere(c)}', label: nomCuisine(c), retirer: () => pays.remove(c)),
    for (final g in Regime.values)
      if (regimes.contains(g)) (cle: 'regime-${g.name}', label: minuscule(g.label), retirer: () => regimes.remove(g)),
    if (prixMax > 0) (cle: 'prix', label: traduction.recPrixMax(prixMax), retirer: () => prixMax = 0),
    if (minutesMax > 0) (cle: 'temps', label: traduction.recDureeMax(dureeCourte(minutesMax)), retirer: () => minutesMax = 0),
    if (dejaFaite != DejaFaite.toutes)
      (cle: 'deja', label: dejaFaite == DejaFaite.oui ? traduction.recDejaCuisinees : traduction.recJamaisCuisinees, retirer: () => dejaFaite = DejaFaite.toutes),
    if (aimees) (cle: 'aimees', label: traduction.recAimees, retirer: () => aimees = false),
  ];
}

String dureeCourte(int minutes) => minutes % 60 == 0 ? traduction.recHeures(minutes ~/ 60) : traduction.recMinutes(minutes);
