import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/bande.dart';
import '../core/cocotte.dart';
import '../core/mots.dart';
import '../core/sejours_textes.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../foyer/sejours.dart';
import '../l10n/l10n.dart';

// Ce que la semaine d'une maison sait des absents (absents, avant_depart), à dates vraies.
class Absences {
  Absences(this.week) : _absents = List<Json>.from(week['absents'] as List? ?? const []);

  final Json week;
  final List<Json> _absents;

  bool vide(int jour, String moment) => _absents.any((x) => x['jour'] == jour && x['moment'] == moment && x['vide'] == true);

  // aucun repas de ce jour à la maison
  bool jourVide(int jour) => vide(jour, 'midi') && vide(jour, 'soir');

  // tout le monde est parti ; dans un séjour, avant l'arrivée et après le départ, personne n'est encore ou n'est plus là : ce n'est pas une absence
  bool parti(int jour, String moment) {
    final sejour = Sejour.lire(week['sejour']);
    return vide(jour, moment) && (sejour == null || sejour.comprend(creneau(dateDuJour(week, jour), moment)));
  }

  // le premier jour où la maison se vide, et le repas qui commence l'absence
  (int, RepasDate)? get depart => switch (_absents.where((x) => parti(x['jour'] as int, x['moment'] as String)).firstOrNull) {
    final x? => (x['jour'] as int, (jour: dateDuJour(week, x['jour'] as int), moment: x['moment'] as String)),
    null => null,
  };

  // le premier repas de retour ; null quand l'absence déborde de la semaine
  RepasDate? get retour {
    if (depart case (final jour, final d)?) {
      for (var c = (jour - 1) * 2 + (d.moment == 'soir' ? 1 : 0); c < 14; c++) {
        final moment = c.isEven ? 'midi' : 'soir';
        if (!vide(c ~/ 2 + 1, moment)) return (jour: dateDuJour(week, c ~/ 2 + 1), moment: moment);
      }
    }
    return null;
  }

  // qui manque des repas alors que d'autres restent, et combien
  Map<String, int> get partiels => {
    for (final x in _absents.where((x) => x['vide'] != true))
      for (final n in List<String>.from(x['noms'] as List)) n: _absents.where((y) => y['vide'] != true && (y['noms'] as List).contains(n)).length,
  };

  // le séjour vers lequel la maison part : le premier encore ouvert
  static Widget? lien(BuildContext context) {
    final s = AppScope.of(context);
    final e = s.sejoursOuverts.firstOrNull;
    if (e == null) return null;
    return Theme(
      data: Theme.of(context).copyWith(colorScheme: Theme.of(context).colorScheme.copyWith(onSurface: BandeEncre.couleurs(context).$2)),
      child: LienSouligne(context.t.sejVoir(e.nom), id: 'voir-sejour', onTap: () => s.selecteur!.basculer(e.id)),
    );
  }
}

// À la place des jours où la maison est vide : « Dimanche soir, tout le monde part ».
class BandeDepart extends StatelessWidget {
  const BandeDepart(this.absences, {super.key});

  final Absences absences;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = AppScope.of(context);
    final (fond, texte) = BandeEncre.couleurs(context);
    final depart = absences.depart!.$2;
    // vide dès le premier repas : l'absence a pu commencer avant cette semaine
    final parti = absences.parti(1, 'midi') || creneau(depart.jour, depart.moment) <= prochainCreneau(s.maintenant);
    final retour = absences.retour;
    return BandeCocotte(
      fond: fond,
      encreClaire: texte,
      titre: parti ? t.sejToutLeMondeParti : majuscule(t.sejToutLeMondePart(quandRepas(depart, s.maintenant))),
      textes: [retour == null ? t.sejNiRepasSemaine : t.sejNiRepas(quandRepas(retour, s.maintenant))],
      cocotte: const Cocotte.fermee(email: Email.cobalt, largeur: 170),
      lien: Absences.lien(context),
    );
  }
}

// Une semaine sans personne : rien à choisir, rien à acheter.
class SemaineSansPersonne extends StatelessWidget {
  const SemaineSansPersonne({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = AppScope.of(context);
    final (fond, texte) = BandeEncre.couleurs(context);
    return RefreshIndicator(
      onRefresh: s.refresh,
      child: ListView(
        padding: sousLaBarre(context, EdgeInsets.zero),
        children: [
          BandeCocotte(
            fond: fond,
            encreClaire: texte,
            titre: s.sejour == null ? t.sejToutLeMondeParti : t.sejHorsDates,
            textes: [t.sejNiRepasSemaine],
            cocotte: const Cocotte.fermee(email: Email.cobalt, largeur: 196),
            lien: Absences.lien(context),
          ),
        ],
      ),
    );
  }
}

// Ce qui ne tiendra pas jusqu'au retour, avec les dates que l'app connaît : la bande jaune des dates limites.
class BandeAvantDepart extends StatelessWidget {
  const BandeAvantDepart(this.avant, {super.key});

  final Json avant;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final depart = avant['depart'] as Json;
    final style = theme.textTheme.bodyLarge?.copyWith(color: Limite.texte, height: 1.25);
    String date(Object? d) => jourDuMois(DateTime.parse(d! as String));
    return Bande(
      couleur: Limite.fond,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Text(t.sejAFinir(quandRepas((jour: DateTime.parse(depart['jour'] as String), moment: depart['moment'] as String), AppScope.of(context).maintenant)), style: theme.textTheme.titleLarge?.copyWith(color: Limite.texte)),
          for (final p in List<Json>.from(avant['plats'] as List))
            Text((p['congelable'] == true ? t.sejAFinirPlatCongeler : t.sejAFinirPlat)('${p['nom']}', portionsDe(p['parts'] as num), date(p['jusqu_au'])), style: style),
          for (final a in List<Json>.from(avant['articles'] as List))
            Text(t.sejAFinirArticle(majuscule('${a['nom']}') + (a['quantite'] == null ? '' : ' (${a['quantite']})'), date(a['jusqu_au'])), style: style),
        ],
      ),
    );
  }
}

// Pourquoi les parts ont baissé : « Sam manque 4 repas cette semaine. »
class LigneAbsents extends StatelessWidget {
  const LigneAbsents(this.week, {super.key});

  final Json week;

  @override
  Widget build(BuildContext context) {
    final partiels = Absences(week).partiels;
    if (partiels.isEmpty) return const SizedBox.shrink();
    return Bande(
      couleur: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Text([for (final MapEntry(:key, :value) in partiels.entries) context.t.sejSans(key, value)].join('\n'), style: Theme.of(context).textTheme.titleSmall),
    );
  }
}

// La cuisine a changé de jour : les premiers jours sont dans la semaine d'avant, ou il en reste sans plan entre les deux.
class Jonction extends StatelessWidget {
  const Jonction(this.week, {super.key});

  final Json week;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final vides = week['jours_vides'] as Json?;
    final deja = dejaPrevus(week);
    // une fois ces jours passés, il n'y a plus rien à expliquer
    final fin = dateDuJour(week, deja);
    final texte = switch (vides) {
      final v? when v['du'] == v['au'] => t.semJourVide(jourEtDate(DateTime.parse(v['du'] as String)), jourEtDate(debutPlan(week))),
      final v? => t.semJoursVides(jourEtDate(DateTime.parse(v['du'] as String)), jourEtDate(DateTime.parse(v['au'] as String)), jourEtDate(debutPlan(week))),
      _ when deja > 0 && AppScope.of(context).maintenant.isBefore(fin.add(const Duration(days: 1))) => t.semDejaPrevus(jourEtDate(fin), jourEtDate(dateDuJour(week, deja + 1))),
      _ => null,
    };
    if (texte == null) return const SizedBox.shrink();
    return Bande(couleur: Theme.of(context).colorScheme.surfaceContainerLow, child: Text(texte, style: Theme.of(context).textTheme.titleSmall));
  }
}

// Un plat gardé au menu que le plan ne sert à personne, ou pas en entier : on l'achèterait et le cuisinerait pour rien.
class SansRepas extends StatelessWidget {
  const SansRepas(this.week, {super.key});

  final Json week;

  // les portions qu'aucun repas ne sert
  num _enTrop(Json p) => (p['portions'] as num) - List<num>.from(p['parts'] as List).fold<num>(0, (s, n) => s + n);

  @override
  Widget build(BuildContext context) {
    final noms = [
      for (final p in List<Json>.from(week['menu']['plats'] as List))
        if (p['retire'] != true && p['parts'] != null)
          if (_enTrop(p) case final n when n >= 1) (p['parts'] as List).isEmpty ? p['nom'] as String : '${p['nom']} (${portionsDe(n)})',
    ];
    if (noms.isEmpty) return const SizedBox.shrink();
    return Bande(couleur: Theme.of(context).colorScheme.surfaceContainerLow, child: Text(context.t.semSansRepas(noms.join(', ')), style: Theme.of(context).textTheme.titleSmall));
  }
}

// À la maison, le séjour de la semaine qui vient ou en cours, à un toucher.
class SejourProche extends StatelessWidget {
  const SejourProche({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final e = s.sejoursOuverts.firstOrNull;
    if (s.sejour != null || e == null || e.sejour!.joursAvant(s.maintenant) > 7) return const SizedBox.shrink();
    return BandeSejour(e);
  }
}

// Le bandeau « le foyer a changé » nomme qui manque ou revient, repas par repas.
String quoiDeChange(BuildContext context, Json week) {
  final textes = [for (final c in List<Json>.from(week['changements'] as List? ?? const [])) ...List<String>.from(c['textes'] as List)];
  return textes.isEmpty ? context.t.semFoyerChange : textes.join('\n');
}
