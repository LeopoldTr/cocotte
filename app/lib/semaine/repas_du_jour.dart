import '../core/api.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';

// Ce qu'une bande de la semaine a à dire d'un jour du plan, lu une fois pour l'affichage, les lecteurs d'écran et la page du jour.
class RepasDuJour {
  RepasDuJour(this.s, this.week, this.jour) : date = dateDuJour(week, jour);

  final AppState s;
  final Json week;
  final int jour;
  final DateTime date;

  // 0 : aujourd'hui n'est pas dans ce plan
  late final int aujourdhui = jourDuPlan(week, s.maintenant) ?? 0;
  late final List<Service> creneaux = planning(week['rapport'] as Json?);

  bool get estAujourdhui => jour == aujourdhui;
  bool get passe => dateDuJour(week, jour).isBefore(DateTime(s.maintenant.year, s.maintenant.month, s.maintenant.day));

  String get nom => majuscule(jours[date.weekday - 1]);
  String get id => joursId[date.weekday - 1];
  Teinte get teinte => const [Teinte.lavande, Teinte.ciel, Teinte.pois, Teinte.radis, Teinte.menthe][(jour - 1) % 5];

  List<Service> a(String moment) => [for (final srv in creneaux) if (srv.jour == jour && srv.moment == moment) srv];

  bool get vide => a('midi').isEmpty && a('soir').isEmpty;

  // les personnes sans plat à ce repas
  List<String> sansRepas(String moment) => [
    for (final nc in List<Json>.from(week['menu']?['non_couverts'] ?? const []))
      if (nc['jour'] == jour && nc['moment'] == moment)
        for (final id in List<String>.from(nc['mangeurs'])) s.membre(id)?['nom'] as String? ?? id,
  ];

  // les services congelés du lendemain, à sortir ce soir-là ; un jour passé ne se décongèle plus. Aujourd'hui, le lendemain peut être dans le plan suivant
  List<Service> get aSortir => passe ? const [] : estAujourdhui ? s.aSortir(s.maintenant) : [for (final srv in creneaux) if (srv.jour == jour + 1 && srv.congele) srv];

  // cuisinée le soir même plutôt qu'à la session
  bool cuisineeCeJour(Service srv) => _plat(srv.id)?['jour_cuisson'] == jour;

  // « Réchauffer 3 min au micro-ondes » ; tant qu'il reste une étape du plat à cocher, « Une fois cuisiné : réchauffer… »
  String? consigne(Service srv) => switch (_plat(srv.id)?['jour_j']) {
    final String texte when texte.trim().isNotEmpty => _aCuisiner(srv.id) ? traduction.semUneFoisCuisine(minuscule(texte.trim())) : texte.trim(),
    _ => null,
  };

  bool _aCuisiner(String plat) => List<Json>.from(week['menu']?['session'] ?? const []).any((e) => e['fait'] != true && List<String>.from(e['pour'] ?? const []).contains(plat));

  Json? _plat(String id) => List<Json>.from(week['menu']?['plats'] ?? const []).where((p) => p['id'] == id).firstOrNull;

  // un plat en partie congelé n'a plus rien au frigo une fois ses portions fraîches servies : sa date n'annonce plus rien
  bool _resteAuFrigo(Json e) => e['congelateur'] == null || creneaux.any((srv) => srv.id == e['plat'] && srv.jour == jour && !srv.congele);

  // un plat servi à aucun repas a sa propre bande (SansRepas)
  // les plats au frigo dont la date limite (calculée par le serveur) tombe ce jour-là, et s'ils sont tous dans ce cas
  (List<String>, bool) get aFinir {
    final auFrigo = [for (final e in List<Json>.from(week['etiquettes'] ?? const [])) if (e['limite'] != null && creneaux.any((srv) => srv.id == e['plat'])) e];
    final limite = '${date.year}-${'${date.month}'.padLeft(2, '0')}-${'${date.day}'.padLeft(2, '0')}';
    final noms = [for (final e in auFrigo) if (e['limite'] == limite && _resteAuFrigo(e)) e['nom'] as String];
    return (noms, noms.length == auFrigo.length);
  }

  // tout ce que montre la bande, noms complets et portions, pour TalkBack
  String get lecture {
    final t = traduction;
    return [
      '$nom ${jourDuMois(date)}${estAujourdhui ? t.semLabelAujourdhui : ''}${vide ? t.semLabelRien : ''}',
      for (final moment in const ['midi', 'soir']) ...[
        for (final srv in a(moment)) '${majuscule(momentTexte(moment))} : ${srv.plat}, ${portionsDe(srv.parts)}${cuisineeCeJour(srv) ? ', ${t.semACuisinerLeSoir}' : ''}',
        if (sansRepas(moment) case final qui when qui.isNotEmpty) t.semMomentRienPour(majuscule(momentTexte(moment)), qui.join(', ')),
      ],
      if (aSortir.isNotEmpty) texteASortir,
    ].join('. ');
  }

  String get texteASortir {
    final plats = {for (final srv in aSortir) nomCourt(srv.plat)}.join(', ');
    return estAujourdhui ? traduction.semSorsCeSoir(plats) : traduction.semSorsLeSoir(plats);
  }
}

const _liaisons = {'de', 'du', 'des', 'aux', 'au', 'à', 'et', 'en', 'avec', 'sauce', 'façon', 'sans'};

// « Dahl de lentilles corail » → « dahl », « Poulet rôti et légumes » → « poulet rôti » : la bande n'a la place que du plat, sa page dit tout
String nomCourt(String nom) {
  final mots = nom.split(RegExp(r'\s+')).takeWhile((m) => !_liaisons.contains(m.toLowerCase()) && !m.startsWith(RegExp("[dl]['’]"))).toList();
  return minuscule(mots.isEmpty ? nom : mots.join(' '));
}

// au milieu d'une phrase ; un sigle (« BBQ ») garde ses capitales
String minuscule(String nom) => nom.length > 1 && nom[1] == nom[1].toLowerCase() ? '${nom[0].toLowerCase()}${nom.substring(1)}' : nom;
