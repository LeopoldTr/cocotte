import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/cocotte.dart';
import '../core/feuille.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'feuille_plat.dart';
import 'remplacer.dart';
import 'semaine_page.dart';

// Le menu d'un plat du plan validé : sa fiche, échanger son repas avec un autre (un dîner dehors mardi…), ou, pas encore commencé, le remplacer ou le retirer.
// creneaux : le planning servi ; premierJour : les jours passés ne se proposent pas.
Future<void> menuRepas(BuildContext context, Json week, Service srv, List<Service> creneaux, int premierJour, Teinte teinte) async {
  final s = AppScope.of(context);
  final t = context.t;
  final semaine = week['semaine'] as String;
  // une étape cochée en cuisine : le plat est commencé, le reste de la session en dépend
  final commence = List<Json>.from(week['menu']['session'] ?? const []).any((e) => (e['pour'] as List).contains(srv.id) && e['fait'] == true);
  String repas(int jour, String moment) => '${jourDe(week, jour)} ${momentTexte(moment)}';
  // remplacer ou retirer vaut pour le plat entier : tous ses repas, pas seulement celui qu'on a touché
  final siens = {for (final x in creneaux) if (x.id == srv.id) repas(x.jour, x.moment)}.toList();
  final action = await feuille<String>(
    context,
    couleur: teinte.de(context),
    builder: (feuille) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EnteteFeuille(id: srv.id, titre: srv.plat, details: [majuscule(repas(srv.jour, srv.moment)), portionsDe(srv.parts)]),
        const SizedBox(height: 16),
        if (s.recette(srv.id) != null) ActionFeuille(LucideIcons.bookOpen, t.semVoirRecette, id: 'voir-recette', onTap: () => Navigator.pop(feuille, 'fiche')),
        ActionFeuille(LucideIcons.arrowUpDown, t.semEchangerAutre, id: 'echanger-repas', onTap: () => Navigator.pop(feuille, 'echanger')),
        if (!commence) ...[
          ActionFeuille(LucideIcons.refreshCw, t.semRemplacerPlat, id: 'remplacer-plat', onTap: () => Navigator.pop(feuille, 'remplacer')),
          ActionFeuille(LucideIcons.minus, t.semRetirerSemaine, id: 'retirer-plat', onTap: () => Navigator.pop(feuille, 'retirer')),
        ] else
          Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 8), child: Text(t.semDejaCommence, style: Theme.of(feuille).textTheme.bodyLarge)),
      ],
    ),
  );
  if (!context.mounted) return;
  switch (action) {
    case 'fiche':
      ouvrirRecette(context, srv.id, portions: portionsCuisinees(week['menu'], srv.id) ?? srv.parts);
    case 'remplacer':
      await remplacer(context, semaine, {'id': srv.id, 'nom': srv.plat}, repas: siens, appliquer: (par) => s.api.put('/semaines/$semaine/plan/plats/${srv.id}', {'par': par}));
    case 'retirer':
      await _retirer(context, semaine, srv, siens);
    case 'echanger':
      await _echanger(context, week, srv, creneaux, premierJour, repas);
  }
}

Future<void> _echanger(BuildContext context, Json week, Service srv, List<Service> creneaux, int premierJour, String Function(int, String) repas) async {
  final s = AppScope.of(context);
  final t = context.t;
  final semaine = week['semaine'] as String;
  final autres = <(int, String), List<Service>>{};
  for (final x in creneaux) {
    if (x.jour < premierJour || (x.jour == srv.jour && x.moment == srv.moment)) continue;
    (autres[(x.jour, x.moment)] ??= []).add(x);
  }
  final cible = await feuille<(int, String)>(
    context,
    couleur: Theme.of(context).colorScheme.surface,
    builder: (feuille) {
      final theme = Theme.of(feuille);
      final teintes = teintesVoisines([for (final xs in autres.values) xs.first.id]);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
            child: Semantics(header: true, namesRoute: true, child: Text(t.semEchangerAvec(repas(srv.jour, srv.moment)), textScaler: echelleTitre(feuille), style: theme.textTheme.headlineLarge)),
          ),
          for (final (i, MapEntry(key: (jour, moment), value: plats)) in autres.entries.indexed)
            Semantics(
              key: ValueKey('echange-${jourId(week, jour)}-$moment'),
              identifier: 'echange-${jourId(week, jour)}-$moment',
              button: true,
              child: Material(
                color: teintes[i].de(feuille),
                child: InkWell(
                  onTap: () => Navigator.pop(feuille, (jour, moment)),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 8, 6),
                    child: Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(majuscule(repas(jour, moment)), style: theme.textTheme.titleLarge),
                              Text({for (final x in plats) x.plat}.join(', '), style: theme.textTheme.bodyMedium),
                            ],
                          ),
                        ),
                        CocotteRecette(plats.first.id, largeur: 88),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
  if (cible == null || !context.mounted) return;
  final a = {'jour': srv.jour, 'moment': srv.moment};
  final b = {'jour': cible.$1, 'moment': cible.$2};
  final messenger = ScaffoldMessenger.of(context);
  await run(context, () async {
    await s.valider(semaine, {'a': a, 'b': b});
    // échanger est sa propre annulation
    messenger.showSnackBar(
      snack(
        t.semRepasEchanges(majuscule(repas(srv.jour, srv.moment)), repas(cible.$1, cible.$2)),
        annuler: () => s.valider(semaine, {'a': a, 'b': b}).catchError((_) => false),
      ),
    );
  });
}

// Retirer ne se défait pas d'un toucher (le plat quitte le plan) : la conséquence est dite avant, ses repas restent à prévoir
Future<void> _retirer(BuildContext context, String semaine, Service srv, List<String> repas) async {
  final s = AppScope.of(context);
  final t = context.t;
  final cuisine = List<String>.from(s.semaineDe(semaine)?['cuisines'] as List? ?? const []).contains(srv.id);
  if (!await confirmer(context, titre: t.semRetirerPlatTitre(srv.plat), texte: [if (cuisine) t.semDejaCuisineRetirer, t.semRetirerPlatTexte(repas.length, repas.join(', '))].join('\n\n'), action: t.retirer, garder: t.semLeGarder) || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  await run(context, () async {
    s.setWeek(await s.api.delete('/semaines/$semaine/plan/plats/${srv.id}') as Json);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(snack(t.semPlatRetire(srv.plat)));
  });
}
