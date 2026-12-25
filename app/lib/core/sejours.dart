import 'dart:math';

import '../l10n/l10n.dart';
import 'api.dart';
import 'state.dart';
import 'weeks.dart';

// Un repas daté, au jour du lieu où il se prend : jamais converti d'un fuseau à l'autre.
typedef RepasDate = ({DateTime jour, String moment});

// Les repas numérotés à la suite, deux par jour, comme bc/sejours.ts
int creneau(DateTime d, String moment) => DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(2000)).inDays * 2 + (moment == 'soir' ? 1 : 0);

// Le prochain repas à l'heure de ce téléphone : midi passe à 14 h, le soir à 21 h
int prochainCreneau(DateTime d) => creneau(d, 'midi') + (d.hour >= 14 ? 1 : 0) + (d.hour >= 21 ? 1 : 0);

Json repasJson(RepasDate r) => {'jour': '${r.jour.year}-${'${r.jour.month}'.padLeft(2, '0')}-${'${r.jour.day}'.padLeft(2, '0')}', 'moment': r.moment};

RepasDate _repas(Object? r) => (jour: DateTime.parse((r! as Json)['jour'] as String), moment: (r as Json)['moment'] as String);

enum EtatSejour { aVenir, enCours, fini, annule }

// Le premier et le dernier repas pris sur place.
class Sejour {
  Sejour(this.debut, this.fin, {this.annule = false});

  // null : une maison
  static Sejour? lire(Object? json) => json is Json ? Sejour(_repas(json['debut']), _repas(json['fin']), annule: json['annule'] == true || json['etat'] == 'annule') : null;

  final RepasDate debut, fin;
  final bool annule;

  Json get json => {'debut': repasJson(debut), 'fin': repasJson(fin), 'annule': annule};

  int get premier => creneau(debut.jour, debut.moment);
  int get dernier => creneau(fin.jour, fin.moment);
  bool comprend(int c) => premier <= c && c <= dernier;

  // les repas que paie son budget quand il tient dans un seul plan, comme budgetDuPlan de bc/sejours.ts ; null : un budget par semaine
  int? get repasDuBudget => dernier < creneau(debut.jour, 'midi') + 14 ? dernier - premier + 1 : null;

  EtatSejour etat(DateTime maintenant) {
    if (annule) return EtatSejour.annule;
    final c = prochainCreneau(maintenant);
    if (c > dernier) return EtatSejour.fini;
    return c >= premier ? EtatSejour.enCours : EtatSejour.aVenir;
  }

  bool ouvert(DateTime maintenant) => switch (etat(maintenant)) {
    EtatSejour.aVenir || EtatSejour.enCours => true,
    _ => false,
  };

  int joursAvant(DateTime maintenant) => creneau(debut.jour, 'midi') ~/ 2 - creneau(maintenant, 'midi') ~/ 2;

  // la première et la dernière semaine de ses repas : le plan qui contient ce jour (targetWeek regarde trois jours plus loin)
  String premiereSemaine(int depart) => _semaineDu(debut.jour, depart);
  String derniereSemaine(int depart) => _semaineDu(fin.jour, depart);
  static String _semaineDu(DateTime d, int depart) => targetWeek(DateTime(d.year, d.month, d.day - 3), depart: depart);
}

// La semaine à préparer ; dans un séjour, jamais avant sa première ni après sa dernière.
String semaineAPreparer(DateTime maintenant, int depart, Sejour? sejour) {
  final cible = targetWeek(maintenant, depart: depart);
  if (sejour == null) return cible;
  final (premiere, derniere) = (sejour.premiereSemaine(depart), sejour.derniereSemaine(depart));
  if (cible.compareTo(premiere) < 0) return premiere;
  return cible.compareTo(derniere) > 0 ? derniere : cible;
}

// Le foyer d'un repas : le séjour qui le contient (celui qui commence le plus tard), sinon la maison affichée, sinon la première.
String? foyerApplique(List<Espace> espaces, int c, String? actif) {
  final enCours = [
    for (final e in espaces)
      if (e.sejour case final x? when !x.annule && x.premier <= c && c <= x.dernier) (e, x.premier),
  ]..sort((a, b) => a.$2 != b.$2 ? b.$2.compareTo(a.$2) : '${b.$1.foyer}'.compareTo('${a.$1.foyer}'));
  if (enCours.firstOrNull case (final e, _)?) return e.id;
  final maisons = [for (final e in espaces) if (e.sejour == null) e.id];
  return maisons.contains(actif) ? actif : maisons.firstOrNull ?? actif;
}

typedef Rappel = (DateTime, String, String);

extension FoyerDuMoment on AppState {
  // l'API garde le budget d'une semaine pleine ; un court séjour montre et règle celui de ses repas
  int get _repasDuBudget => sejour?.repasDuBudget ?? 14;
  int? get budget => switch (reglages['budget_max'] as num?) {
    final parSemaine? => max(1, (parSemaine * _repasDuBudget / 14).round()),
    _ => null,
  };
  Future<void> reglerBudget(int n) => regler({'budget_max': n * 14 / _repasDuBudget});

  // les séjours de ce téléphone à venir ou en cours, hors celui affiché, du plus proche au plus lointain
  List<Espace> get sejoursOuverts => [
    for (final e in selecteur?.espaces ?? const <Espace>[])
      if (e.id != espace && (e.sejour?.ouvert(maintenant) ?? false)) e,
  ]..sort((a, b) => a.sejour!.premier.compareTo(b.sejour!.premier));

  List<Espace> get sejoursPasses => [
    for (final e in selecteur?.espaces ?? const <Espace>[])
      if (e.id != espace && !(e.sejour?.ouvert(maintenant) ?? true)) e,
  ]..sort((a, b) => b.sejour!.premier.compareTo(a.sejour!.premier));

  Espace? get maison => (selecteur?.espaces ?? const <Espace>[]).where((e) => e.id != espace && e.sejour == null).firstOrNull;

  // « Le chalet, semaine du 27 déc. » dès qu'un séjour existe ; sinon le titre d'avant
  String titreSemaine(String id) {
    final date = dateSemaine(id, debutDe(id));
    final nom = me?['foyer']?['nom'] as String?;
    final plusieurs = sejour != null || (selecteur?.espaces.any((e) => e.sejour?.ouvert(maintenant) ?? false) ?? false);
    return nom != null && plusieurs ? traduction.semaineDuFoyer(nom, date) : traduction.semaineDu(date);
  }

  // Les rappels de tous les foyers qui comptent, chacun avec son nom : un séjour se prépare d'avance, une maison se tait quand on n'y est pas.
  List<Rappel> get rappelsDesFoyers {
    final etats = [this, ...ailleurs];
    final espaces = selecteur?.espaces ?? const <Espace>[];
    if (etats.length == 1 && sejour == null && espaces.every((e) => e.sejour == null)) return rappelsAVenir;
    bool compte(AppState s, DateTime quand) => s.sejour == null ? foyerApplique(espaces, prochainCreneau(quand), s.espace) == s.espace : s.sejour!.ouvert(maintenant);
    return [
      for (final s in etats)
        for (final (quand, titre, corps) in s.rappelsAVenir)
          if (compte(s, quand)) (quand, etats.length == 1 ? titre : traduction.rappelDuFoyer('${s.me?['foyer']?['nom']}', titre), corps),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
  }
}
