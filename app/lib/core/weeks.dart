import 'package:intl/intl.dart';

import '../l10n/l10n.dart';
import 'api.dart';

// Semaines ISO, comme le moteur ; le plan de la semaine W commence le lendemain de la session (jour depart, 1 lundi … 7 dimanche) et son jour 4 tombe dans W.
String isoWeek(DateTime d) {
  final date = DateTime.utc(d.year, d.month, d.day);
  final thursday = date.add(Duration(days: 4 - date.weekday));
  final week = thursday.difference(DateTime.utc(thursday.year)).inDays ~/ 7 + 1;
  return '${thursday.year}-W${week.toString().padLeft(2, '0')}';
}

// La semaine à préparer : celle du plan qui contient dans 3 jours, donc la suivante dès 2 jours avant sa session (session le dimanche : dès le vendredi)
String targetWeek(DateTime now, {int depart = 1}) {
  final d = DateTime(now.year, now.month, now.day + 3);
  return isoWeek(DateTime(d.year, d.month, d.day + 4 - ((d.weekday - depart + 7) % 7 + 1)));
}

// Le plan commence le lendemain de la session : session samedi (6), jour 1 dimanche (7)
int departDe(int jourSession) => jourSession % 7 + 1;

DateTime mondayOf(String week) {
  final year = int.parse(week.substring(0, 4));
  final number = int.parse(week.substring(6));
  final jan4 = DateTime.utc(year, 1, 4);
  return jan4.subtract(Duration(days: jan4.weekday - 1)).add(Duration(days: 7 * (number - 1)));
}

String shiftWeek(String week, int delta) => isoWeek(mondayOf(week).add(Duration(days: 7 * delta)));

// Le jour 1 du plan de la semaine W, comme debutDuPlan de bc/calendrier.ts : entre le vendredi d'avant et le jeudi de W
DateTime debutDuPlan(String semaine, int depart) {
  final lundi = mondayOf(semaine);
  return DateTime(lundi.year, lundi.month, lundi.day - 3 + (depart - 5 + 7) % 7);
}

// Le jour 1 du plan d'une semaine du serveur (debut_plan) ; une réponse plus ancienne commence lundi
DateTime debutPlan(Json week) => switch (week['debut_plan']) {
  final String d => DateTime.parse(d),
  _ => debutDuPlan(week['semaine'] as String, week['depart'] as int? ?? 1),
};

// La date du jour j du plan (jour 0 : la session)
DateTime dateDuJour(Json week, int jour) {
  final debut = debutPlan(week);
  return DateTime(debut.year, debut.month, debut.day + jour - 1);
}

// Les premiers jours que le plan d'avant sert encore : la cuisine a changé de jour (bc/jonction.ts)
int dejaPrevus(Json week) => (week['deja_prevus'] as num? ?? 0).toInt();

// Le jour où l'on cuisine cette semaine : la veille du premier jour qu'elle sert
DateTime dateSession(Json week) => dateDuJour(week, dejaPrevus(week));

// Le jour du plan (1 à 7) qui tombe à la date d, null hors du plan
int? jourDuPlan(Json week, DateTime d) {
  final debut = debutPlan(week);
  final j = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(debut.year, debut.month, debut.day)).inDays + 1;
  return j >= 1 && j <= 7 ? j : null;
}

// Le jour des courses qui nourrit une session : le dernier jourCourses (1 lundi … 7 dimanche) jusqu'à la session incluse, la session elle-même sans réglage
DateTime dateDesCourses(DateTime session, int? jourCourses) =>
    DateTime(session.year, session.month, session.day - (session.weekday - (jourCourses ?? session.weekday) + 7) % 7);

// les noms des jours dans la langue active : « lundi » ou « Monday »
List<String> get jours => _noms(DateFormat.EEEE);

List<String> get joursCourts => _noms(DateFormat.E);

// 2024-01-01 tombe un lundi
List<String> _noms(DateFormat Function([String?]) format) => [for (var i = 0; i < 7; i++) format(langue).format(DateTime(2024, 1, 1 + i))];

// les identifiants Semantics (lus par Maestro) ne suivent pas la langue
const joursId = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];

// le créneau d'un service (« midi » / « soir » côté serveur) dans la langue active
String momentTexte(String moment) => moment == 'midi' ? traduction.momentMidi : traduction.momentSoir;

// « 2 portions », « 1,5 portions » : le pluriel d'un nombre à virgule suit l'entier au-dessus
String portionsDe(num n) => traduction.portions(partsTexte(n), n.ceil());

String majuscule(String mot) => '${mot[0].toUpperCase()}${mot.substring(1)}';

// « mardi » : le vrai jour de la semaine du jour j du plan, qui ne commence pas forcément lundi
String jourDe(Json week, int jour) => jours[dateDuJour(week, jour).weekday - 1];

String jourId(Json week, int jour) => joursId[dateDuJour(week, jour).weekday - 1];

// « 18 oct. » ou « Oct 18 » : le jour 1 du plan quand on le connaît, sinon le lundi
String dateSemaine(String week, [DateTime? debut]) => DateFormat.MMMd(langue).format(debut ?? mondayOf(week));

// « Semaine du 18 oct. »
String semaineDu(String week, [DateTime? debut]) => traduction.semaineDu(dateSemaine(week, debut));

// « lundi 28 septembre »
String jourEtDate(DateTime d) => DateFormat.MMMMEEEEd(langue).format(d);

// « 14 oct. », insécable
String jourDuMois(DateTime d) => DateFormat.MMMd(langue).format(d).replaceAll(' ', '\u00a0');

// « 18:42 » en français, « 6:42 PM » en anglais
String heureCourte(DateTime t) => (langue == 'fr' ? DateFormat.Hm(langue) : DateFormat.jm(langue)).format(t);

// « 14 h 05 »
String heureComplete(DateTime t) => langue == 'fr' ? '${t.hour}\u00a0h\u00a0${t.minute.toString().padLeft(2, '0')}' : DateFormat.jm(langue).format(t);

// « 19 h », « 7 PM » : un rappel tombe à l'heure pile
String heureRonde(DateTime t) => langue == 'fr' ? '${t.hour}\u00a0h' : DateFormat.j(langue).format(t);

// « sam. 18:42 » dans les six derniers jours, la date au-delà : le jour seul deviendrait ambigu
String horodatage(DateTime t, DateTime maintenant) =>
    maintenant.difference(t).inDays < 6 ? '${joursCourts[t.weekday - 1]}\u00a0${heureCourte(t)}' : jourDuMois(t);

// Un service du planning calculé par bc.ts (rapport.planning / apercu.planning) : jour, moment, plat, portions, mangeurs, congelé.
// bc.ts reste la source de vérité pour la garde (plafonnée à 3 j, 2 j pour le poisson) ; jour est le jour du plan (1 : le lendemain de la session).
typedef Service = ({int jour, String moment, String id, String plat, num parts, List<String> mangeurs, bool congele});

// id/parts/mangeurs n'existaient pas avant ce lot : une semaine déjà validée avant la mise à jour du serveur les lit absents.
List<Service> planning(Json? rapport) => [
  for (final j in List<Json>.from(rapport?['planning'] ?? const []))
    for (final r in List<Json>.from(j['repas']))
      (
        jour: j['jour'] as int,
        moment: r['moment'] as String,
        id: r['id'] as String? ?? '',
        plat: r['plat'] as String,
        parts: r['parts'] as num? ?? 1,
        mangeurs: List<String>.from(r['mangeurs'] ?? const []),
        congele: r['congele'] == true,
      ),
];

// Une recette ouverte depuis un repas montre tout ce qu'on cuisine pour la semaine, pas la part de ce repas
num? portionsCuisinees(Json? menu, String id) => List<Json>.from(menu?['plats'] ?? const []).where((p) => p['id'] == id).firstOrNull?['portions'];

// Le seul formatage décimal de l'app : la virgule du français, le point de l'anglais, sans séparateur de milliers
String decimal(num n, int chiffres) => NumberFormat(chiffres == 0 ? '0' : '0.${'0' * chiffres}', langue).format(n);

String duree(num minutes) {
  final m = (minutes / 5).round() * 5;
  return m < 60 ? traduction.dureeMinutes(m) : traduction.dureeHeures(m ~/ 60, (m % 60).toString().padLeft(2, '0'));
}

// 2,5 portions
String partsTexte(num n) => n == n.round() ? '${n.round()}' : decimal(n, 1);

// Le déroulé existe et toutes ses étapes sont cochées
bool sessionFinie(Json? week) {
  final steps = List<Json>.from(week?['menu']?['session'] ?? const []);
  return steps.isNotEmpty && steps.every((e) => e['fait'] == true);
}

// La suivante, validée, devient l'active avant le vendredi quand l'active n'a pas de menu ou que sa session est finie
bool avanceeTot(Json? active, Json? suivante) => suivante?['menu'] != null && (active?['menu'] == null || sessionFinie(active));

// Les problèmes du contrôle (bc/problemes.ts) : { code, bloquante, texte } ; bloquants garde ceux qui empêchent de valider
List<String> textes(Object? problemes, {bool bloquants = false}) => [
  for (final p in List<Json>.from(problemes as List? ?? const []))
    if (!bloquants || p['bloquante'] == true) p['texte'] as String,
];
