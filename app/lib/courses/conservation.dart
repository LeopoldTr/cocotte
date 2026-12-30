import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/vient_d_arriver.dart';
import '../l10n/l10n.dart';
import 'achats.dart';

// Ce que le serveur dit de la conservation d'une ligne (bc/peremption.ts) ; une ancienne semaine sans ces champs se garde
bool seGarde(Json c) => c['se_garde'] != false;

// une de ses cuissons précède la date des courses (bc/peremption.ts) : elle s'affiche à part
bool cuiteAvant(Json c) => c['cuisson_avant_courses'] is String;

// Quand acheter une ligne qui ne se garde pas : déjà cuisinée avant ces courses, en plusieurs achats, ou à partir d'une date
String quandAcheter(Json c) {
  final achats = List<String>.from(c['achats'] as List? ?? const []);
  if (cuiteAvant(c)) return traduction.couCuisineAvant(dateCourte(c['cuisson_avant_courses'] as String));
  if (achats.length < 2) return traduction.couDes(dateCourte(c['acheter_des'] as String));
  final dates = [for (final (i, d) in achats.indexed) i == 0 ? traduction.couAchatDes(dateCourte(d)) : traduction.couAchatPuisDes(dateCourte(d))];
  return traduction.couEnPlusieursFois(achats.length, dates.join(', '));
}

// sa date d'emballage vaut d'être notée (bc/peremption.ts)
bool perissable(Json c) => c['perissable'] == true;

// la date lue face à la limite que donne le serveur (limite_peremption, bc/peremption.ts), pour alerter avant même sa réponse
bool peremptionCourte(String peremption, Json c) => c['limite_peremption'] is String && peremption.compareTo(c['limite_peremption'] as String) < 0;

// Les dates que le serveur accepte (plageDesDates de bc/peremption.ts) : un an en arrière, trois en avant
(DateTime, DateTime) plageDesDates(DateTime maintenant) {
  final jour = DateTime(maintenant.year, maintenant.month, maintenant.day);
  return (DateTime(jour.year, jour.month, jour.day - 365), DateTime(jour.year, jour.month, jour.day + 3 * 365));
}

// Le calendrier plante sur une date initiale hors de sa plage : la plage s'élargit pour la contenir
Future<DateTime?> _calendrier(BuildContext context, {required DateTime initiale, required String aide}) async {
  final (debut, fin) = plageDesDates(AppScope.of(context).maintenant);
  // sinon, le calendrier fermé, le champ d'ajout reprend le focus et rouvre le clavier
  FocusManager.instance.primaryFocus?.unfocus();
  final jour = await showDatePicker(
    context: context,
    initialDate: initiale,
    firstDate: initiale.isBefore(debut) ? initiale : debut,
    lastDate: initiale.isAfter(fin) ? initiale : fin,
    helpText: aide,
  );
  // le second coup d'un double appui sur « OK » cocherait l'article découvert
  if (context.mounted) ignorerLeSecondCoup(context);
  return jour;
}

String _iso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

// « jeu. 11 déc. », insécable
String dateCourte(String iso) => DateFormat.MMMEd(langue).format(DateTime.parse(iso)).replaceAll(' ', '\u00a0');

// La date prévue des courses : en changer recalcule ce qui peut s'acheter d'avance
class DateCourses extends StatelessWidget {
  const DateCourses(this.week, {super.key});

  final Json week;

  Future<void> _changer(BuildContext context) async {
    final s = AppScope.of(context);
    final semaine = week['semaine'] as String;
    final choisie = await _calendrier(context, initiale: DateTime.parse(week['date_courses'] as String), aide: context.t.couDateCoursesAide);
    if (choisie == null || !context.mounted) return;
    await run(context, () async => s.setWeek(await s.api.put('/semaines/$semaine/date-courses', {'date': _iso(choisie)}) as Json));
  }

  @override
  Widget build(BuildContext context) {
    final date = week['date_courses'] as String?;
    if (date == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Semantics(
        identifier: 'date-courses',
        button: true,
        child: Material(
          color: theme.colorScheme.surface,
          child: InkWell(
            onTap: () => _changer(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 18, 12),
              child: Row(
                children: [
                  Expanded(child: Text(context.t.couDatePrevue(dateCourte(date)), textScaler: echelleTitre(context), style: theme.textTheme.titleLarge)),
                  Icon(LucideIcons.pencil, semanticLabel: context.t.couChanger),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// La date lue sur l'emballage, au calendrier : null si on renonce
Future<String?> saisirPeremption(BuildContext context, {String? actuelle}) async {
  final d = await _calendrier(context, initiale: actuelle == null ? AppScope.of(context).maintenant : DateTime.parse(actuelle), aide: context.t.couPeremptionAide);
  return d == null ? null : _iso(d);
}

// Sous une ligne cochée périssable : la date notée (en rouge si elle tombe avant le jour où il est cuisiné), ou de quoi la noter
class PeremptionLigne extends StatelessWidget {
  const PeremptionLigne({super.key, required this.c, required this.peremption, required this.onNoter});

  final Json c;
  final String? peremption;
  final VoidCallback onNoter;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final p = peremption;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (p != null && peremptionCourte(p, c)) Alerte(t.couPeremptionCourte(dateCourte(p), dateCourte(c['limite_peremption'] as String))),
        Semantics(
          key: ValueKey('peremption-${repere(c['nom'] as String)}'),
          identifier: 'peremption-${repere(c['nom'] as String)}',
          child: LienSouligne(p == null ? t.couNoterPeremption : t.couPeremption(dateCourte(p)), onTap: onNoter),
        ),
      ],
    );
  }
}

// Le texte partagé de ce qui attend : « - filet de dinde (500 g), dès le sam. 26 déc. », puis ce qui est déjà cuisiné avant ces courses
String plusTardAPartager(List<Json> articles) => [
  for (final (titre, xs) in [(traduction.couPlusTard, articles.where((c) => !cuiteAvant(c))), (traduction.couAvantCourses, articles.where(cuiteAvant))])
    if (xs.isNotEmpty) '$titre\n${xs.map((c) => '- ${c['nom']} (${aPrendre(c)}), ${_minuscule(quandAcheter(c))}').join('\n')}',
].join('\n\n');

String _minuscule(String s) => s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);
