import '../courses/article.dart';
import '../l10n/l10n.dart';
import 'api.dart';
import 'state.dart';
import 'weeks.dart';

// Ce que le plan sert à une date, et les rappels du soir : un plan commence le lendemain de la session, n'importe quel jour de la semaine.
extension Agenda on AppState {
  // la semaine chargée (cible ou précédente) dont le plan contient la date d, et le jour du plan qui y tombe
  (Json, int)? planDu(DateTime d) {
    for (final w in [week, semainePassee]) {
      if (w == null) continue;
      if (jourDuPlan(w, d) case final jour? when jour > dejaPrevus(w)) return (w, jour);
    }
    return null;
  }

  // tous les plats servis à ce créneau, avec leur service (portions, mangeurs, congelé) — calculé par bc.ts
  List<Service> repas(DateTime d, String moment) {
    final (w, jour) = planDu(d) ?? (null, 0);
    return [for (final srv in planning(w?['rapport'])) if (srv.jour == jour && srv.moment == moment) srv];
  }

  // les services congelés du lendemain, avec leurs seules portions : on les sort ce soir
  List<Service> aSortir(DateTime soir) {
    final (w, jour) = planDu(DateTime(soir.year, soir.month, soir.day + 1)) ?? (null, 0);
    return [for (final srv in planning(w?['rapport'])) if (srv.jour == jour && srv.congele) srv];
  }

  // le premier jour que sert le plan d'une semaine : celle chargée si on l'a, sinon d'après le jour de session réglé
  DateTime debutDe(String s) => switch (semaineDe(s)) {
    final w? => dateDuJour(w, dejaPrevus(w) + 1),
    _ => debutDuPlan(s, departDe(jourSession)),
  };

  // le jour où l'on cuisine cette semaine, tant qu'il n'est pas passé : un séjour prévu au dernier moment se cuisine sur place
  String? jourDeSession(Json w) {
    final j = dateSession(w);
    return j.isBefore(DateTime(maintenant.year, maintenant.month, maintenant.day)) ? null : jours[j.weekday - 1];
  }

  int? get jourCourses => (reglages['jour_courses'] as num?)?.toInt();

  // le jour où les courses de cette semaine se font (courses_prevues) ; une semaine lue sur un ancien serveur le déduit du réglage
  DateTime _jourDesCourses(Json w) => switch (w['courses_prevues']) {
    final String d => DateTime.parse(d),
    _ => dateDesCourses(dateSession(w), jourCourses),
  };

  // les courses de cette semaine sont faites : dépense notée, liste finie, ou leur soir passé avec au moins un article coché ; sans rien cocher, le lendemain
  bool coursesFaites(Json w) {
    if (w['menu'] == null) return false;
    final lue = avecEnvois(w, envois);
    if (lue['depense_reelle'] != null) return true;
    final coches = cochesDe(w['semaine'] as String);
    final commencees = coches.values.any((c) => c['coche'] == true) || List<Json>.from(w['cochees'] as List? ?? const []).isNotEmpty;
    if (commencees && articlesRestants(lue, coches) == 0) return true;
    final d = _jourDesCourses(w);
    return !maintenant.isBefore(commencees ? DateTime(d.year, d.month, d.day, 19) : DateTime(d.year, d.month, d.day + 1));
  }

  // 19 h le jour des courses de la semaine cible, au retour du magasin : seulement pour un plan validé dont la dépense manque
  DateTime? get soirDesCourses {
    final w = week;
    if (w == null || w['menu'] == null || avecEnvois(w, envois)['depense_reelle'] != null) return null;
    final d = _jourDesCourses(w);
    return DateTime(d.year, d.month, d.day, 19);
  }

  // la notification « Combien as-tu dépensé ? » : à venir, sinon rien à programmer (déjà passée, la carte de Semaine prend le relais)
  DateTime? get rappelDepense => switch (soirDesCourses) {
    final soir? when soir.isAfter(maintenant) => soir,
    _ => null,
  };

  // la carte de Semaine : les courses sont faites et la dépense manque toujours
  bool get depenseAttendue => soirDesCourses != null && coursesFaites(week!);

  // une semaine où l'on mange ici : ni celle où toute la maison est partie, ni celle qui déborde d'un séjour
  bool _aCuisiner(String s) =>
      semaineDe(s)?['objectif'] != 0 && (sejour == null || (s.compareTo(sejour!.premiereSemaine(departDe(jourSession))) >= 0 && s.compareTo(sejour!.derniereSemaine(departDe(jourSession))) <= 0));

  // la veille au soir de chaque service congelé, la veille de la session une fois la semaine choisie, et 2 jours avant la session sinon
  List<(DateTime, String, String)> get rappelsAVenir {
    final now = maintenant;
    final t = traduction;
    final depart = departDe(jourSession);
    DateTime a(DateTime jour, int heure) => DateTime(jour.year, jour.month, jour.day, heure);
    // une seule notification par soir, même quand le midi et le soir du lendemain sortent tous deux du congélateur
    final aSortirLe = <DateTime, List<String>>{};
    for (final w in [semainePassee, week, suivante]) {
      if (w?['rapport'] case final Json rapport) {
        for (final srv in planning(rapport)) {
          if (srv.congele) (aSortirLe[a(dateDuJour(w!, srv.jour - 1), 19)] ??= []).add(t.rappelSortirPlat(srv.plat, portionsDe(srv.parts), momentTexte(srv.moment)));
        }
      }
    }
    // le prochain « choisis le menu » : 2 jours avant la session d'un des plans à venir
    final (choix, prochain) = [
      for (var i = 0; i < 3; i++) (shiftWeek(semaine, i), a(debutDuPlan(shiftWeek(semaine, i), depart).subtract(const Duration(days: 3)), 18)),
    ].firstWhere((c) => c.$2.isAfter(now) && _aCuisiner(c.$1), orElse: () => (semaine, now));
    return [
      for (final MapEntry(key: soir, value: plats) in aSortirLe.entries)
        (soir, t.rappelSortirTitre, t.rappelSortirCorps(plats.join(' · '))),
      for (final w in [week, suivante])
        if (w != null && w['menu'] != null)
          (a(dateDuJour(w, dejaPrevus(w) - 1), 19), t.rappelBatchTitre, t.rappelBatchCorps(jours[dateSession(w).weekday - 1])),
      // le menu n'existe pas encore : il faut choisir les idées
      if (semaineDe(choix)?['menu'] == null) (prochain, t.rappelMenuTitre, t.rappelMenuCorps),
    ].where((r) => r.$1.isAfter(now)).toList()..sort((a, b) => a.$1.compareTo(b.$1));
  }
}
