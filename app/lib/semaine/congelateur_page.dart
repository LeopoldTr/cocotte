import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/bande.dart';
import '../core/cocotte.dart';
import '../core/icones.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'bandes.dart';
import 'repas_du_jour.dart';

// Ce que le plan garde encore au congélateur : les portions servies après aujourd'hui (celles du jour en sont sorties la veille)
List<Service> congelesAVenir(AppState s, Json week) {
  final aujourdhui = DateTime(s.maintenant.year, s.maintenant.month, s.maintenant.day);
  return [for (final srv in planning(week['rapport'] as Json?)) if (srv.congele && dateDuJour(week, srv.jour).isAfter(aujourdhui)) srv];
}

num _portions(List<Service> xs) => xs.fold<num>(0, (n, x) => n + x.parts);

// En bas de la semaine : ce qui attend au froid ou au placard, sa page au toucher.
class BandeCongelateur extends StatelessWidget {
  const BandeCongelateur(this.week, {super.key});

  final Json week;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final theme = Theme.of(context);
    final congeles = congelesAVenir(s, week);
    // avant les courses, il n'y a rien à finir
    final restes = s.coursesFaites(week) ? List.from(week['restes'] ?? const []).length : 0;
    if (congeles.isEmpty && restes == 0) return const SizedBox();
    return Semantics(
      identifier: 'congelateur',
      button: true,
      child: Material(
        color: Froid.fond,
        child: InkWell(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AppScope(state: s, child: CongelateurPage(semaine: week['semaine'] as String)))),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(congeles.isEmpty ? t.semRestes(restes) : t.semAuCongelateur(portionsDe(_portions(congeles))), style: theme.textTheme.titleLarge?.copyWith(color: Froid.texte)),
                      if (congeles.isNotEmpty && restes > 0) Text(t.semEtRestes(t.semRestes(restes)), style: theme.textTheme.bodyMedium?.copyWith(color: Froid.texte)),
                    ],
                  ),
                ),
                const Icon(LucideIcons.chevronRight, color: Froid.texte),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Le congélateur vu du plan : quoi sortir quel soir, puis ce qui reste des courses. Pas un inventaire : l'app ne sait pas ce qu'il contient d'autre.
class CongelateurPage extends StatelessWidget {
  const CongelateurPage({super.key, required this.semaine});

  final String semaine;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final theme = Theme.of(context);
    final week = s.semaineDe(semaine) ?? const {};
    final congeles = week.isEmpty ? const <Service>[] : congelesAVenir(s, week);
    final restes = List<Json>.from(s.coursesFaites(week) ? week['restes'] ?? const [] : const []);
    // le jour où il est servi → ce qu'on sort la veille au soir
    final parJour = <int, List<Service>>{};
    for (final srv in congeles) {
      (parJour[srv.jour] ??= []).add(srv);
    }
    return Scaffold(
      appBar: AppBar(systemOverlayStyle: heure(fond: Brightness.dark), backgroundColor: Froid.fond, foregroundColor: Froid.texte),
      body: ListView(
        padding: sousLaBarre(context, EdgeInsets.zero),
        children: [
          Bande(
            couleur: Froid.fond,
            marge: const EdgeInsets.fromLTRB(20, 0, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Semantics(
                  header: true,
                  child: Text(congeles.isEmpty ? t.semRienAuCongelateur : t.semAuCongelateur(portionsDe(_portions(congeles))), textScaler: echelleTitre(context), style: theme.textTheme.displayMedium?.copyWith(color: Froid.texte)),
                ),
                Text(t.semPasUnInventaire, style: theme.textTheme.bodyLarge?.copyWith(color: Froid.texte)),
              ],
            ),
          ),
          for (final (i, MapEntry(key: jour, value: services)) in parJour.entries.indexed)
            Bande(
              // la nuit, le ciel se confondrait avec l'en-tête : il passe en dernier
              couleur: Teinte.values[const [3, 4, 1, 2, 0][i % 5]].de(context),
              marge: const EdgeInsets.fromLTRB(20, 16, 12, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(header: true, child: Text(t.semASortirLe(jourDe(week, jour - 1)), style: theme.textTheme.titleLarge)),
                  Text(t.semPourLe(jourDe(week, jour)), style: theme.textTheme.bodyLarge),
                  const SizedBox(height: 10),
                  PartsCongelees(services),
                ],
              ),
            ),
          if (restes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  Semantics(header: true, child: Text(congeles.isEmpty ? t.semIlTeReste : t.semIlTeResteAussi, style: theme.textTheme.titleLarge)),
                  for (final r in restes)
                    MergeSemantics(
                      child: Row(
                        spacing: 14,
                        children: [
                          FoodIcon(r['nom'] as String, size: 64),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(r['quantite'] as String, style: theme.textTheme.titleLarge),
                                Text([r['nom'], if ((r['conseil'] as String?)?.isNotEmpty == true) r['conseil']].join(', '), style: theme.textTheme.bodyLarge),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// Des portions sous couvercle, deux par ligne ; une par ligne en grand texte.
class PartsCongelees extends StatelessWidget {
  const PartsCongelees(this.services, {super.key, this.moment = false});

  final List<Service> services;
  // dire aussi pour quel repas du lendemain
  final bool moment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.t;
    return LayoutBuilder(
      builder: (_, c) => Wrap(
        runSpacing: 10,
        children: [
          for (final x in services)
            SizedBox(
              width: texteAgrandi(context) || moment ? c.maxWidth : c.maxWidth / 2,
              child: MergeSemantics(
                child: Row(
                  spacing: 8,
                  children: [
                    CocotteRecette(x.id, largeur: 64, fermee: true),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(fit: BoxFit.scaleDown, child: Text(portionsDe(x.parts), style: theme.textTheme.titleLarge?.copyWith(fontSize: 18))),
                          Text(moment ? t.semPourDemain(minuscule(x.plat), momentTexte(x.moment)) : nomCourt(x.plat), semanticsLabel: moment ? null : x.plat, style: theme.textTheme.bodyMedium?.copyWith(height: 1.15)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
