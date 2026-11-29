import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'proposition.dart';
import 'semaine_page.dart';

// Le menu d'un plat du plan validé : sa fiche, échanger son repas avec un autre (un dîner dehors mardi…), ou, pas encore commencé, le remplacer ou le retirer.
// creneaux : le planning servi ; premierJour : les jours passés ne se proposent pas.
Future<void> menuRepas(BuildContext context, Json week, Service srv, List<Service> creneaux, int premierJour) async {
  final s = AppScope.of(context);
  final t = context.t;
  final semaine = week['semaine'] as String;
  // une étape cochée en cuisine : le plat est commencé, le reste de la session en dépend
  final commence = List<Json>.from(week['menu']['session'] ?? const []).any((e) => (e['pour'] as List).contains(srv.id) && e['fait'] == true);
  final pasCommence = commence ? null : Text(t.semPasCommence);
  final dejaCommence = commence ? Text(t.semDejaCommence) : null;
  String repas(int jour, String moment) => '${nomDuJour(week, jour)} ${momentTexte(moment)}';
  final fiche = s.recette(srv.id) == null ? null : () => ouvrirRecette(context, srv.id, portions: portionsCuisinees(week['menu'], srv.id) ?? srv.parts);
  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    // la feuille est une autre route : l'illustration y lit l'état
    builder: (sheet) => AppScope(
      state: s,
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            leading: IllustrationRecette(srv.id, largeur: 48),
            title: Text(srv.plat),
            subtitle: Text(repas(srv.jour, srv.moment)),
            trailing: fiche == null ? null : const Icon(LucideIcons.chevronRight),
            onTap: fiche == null ? null : () => Navigator.pop(sheet, 'fiche'),
          ),
          const Divider(),
          Semantics(
            identifier: 'echanger-repas',
            child: ListTile(leading: const Icon(LucideIcons.arrowUpDown), title: Text(t.semEchangerAutre), onTap: () => Navigator.pop(sheet, 'echanger')),
          ),
          Semantics(
            identifier: 'remplacer-plat',
            child: ListTile(
              enabled: !commence,
              leading: const Icon(LucideIcons.refreshCw),
              title: Text(t.semRemplacerPlat),
              subtitle: dejaCommence ?? pasCommence,
              onTap: () => Navigator.pop(sheet, 'remplacer'),
            ),
          ),
          Semantics(
            identifier: 'retirer-plat',
            child: ListTile(
              enabled: !commence,
              leading: const Icon(LucideIcons.calendarX),
              title: Text(t.semRetirerSemaine),
              subtitle: dejaCommence,
              onTap: () => Navigator.pop(sheet, 'retirer'),
            ),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  if (action == 'fiche') return fiche!();
  if (action == 'remplacer') return remplacer(context, semaine, {'id': srv.id, 'nom': srv.plat}, appliquer: (par) => s.api.put('/semaines/$semaine/plan/plats/${srv.id}', {'par': par}));
  if (action == 'retirer') return _retirer(context, semaine, srv);
  if (action != 'echanger') return;

  final autres = <(int, String), List<String>>{};
  for (final x in creneaux) {
    if (x.jour < premierJour || (x.jour == srv.jour && x.moment == srv.moment)) continue;
    (autres[(x.jour, x.moment)] ??= []).add(x.plat);
  }
  final cible = await showModalBottomSheet<(int, String)>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      builder: (_, controller) => ListView(
        controller: controller,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(t.semEchangerAvec(repas(srv.jour, srv.moment)), style: Theme.of(sheet).textTheme.titleMedium),
          ),
          for (final MapEntry(key: (jour, moment), value: plats) in autres.entries)
            Semantics(
              key: ValueKey('echange-${jourId(week, jour)}-$moment'),
              identifier: 'echange-${jourId(week, jour)}-$moment',
              child: ListTile(title: Text(repas(jour, moment)), subtitle: Text(plats.join(' · ')), onTap: () => Navigator.pop(sheet, (jour, moment))),
            ),
        ],
      ),
    ),
  );
  if (cible == null || !context.mounted) return;
  final a = {'jour': srv.jour, 'moment': srv.moment};
  final b = {'jour': cible.$1, 'moment': cible.$2};
  final messenger = ScaffoldMessenger.of(context);
  await run(context, () async {
    await s.valider(week['semaine'] as String, {'a': a, 'b': b});
    // échanger est sa propre annulation
    messenger.showSnackBar(
      snack(
        t.semRepasEchanges(repas(srv.jour, srv.moment), repas(cible.$1, cible.$2)),
        annuler: () => s.valider(week['semaine'] as String, {'a': a, 'b': b}).catchError((_) => false),
      ),
    );
  });
}

// Retirer ne se défait pas d'un toucher (le plat quitte le plan) : la conséquence est dite avant, ses repas restent à prévoir
Future<void> _retirer(BuildContext context, String semaine, Service srv) async {
  final s = AppScope.of(context);
  final t = context.t;
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(t.semRetirerPlatTitre(srv.plat)),
      content: Text(t.semRetirerPlatTexte),
      actions: [
        Semantics(identifier: 'garder-plat', child: TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(t.semGarder))),
        Semantics(identifier: 'confirmer-retirer', child: TextButton(onPressed: () => Navigator.pop(dialog, true), child: Text(t.retirer))),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  await run(context, () async {
    s.setWeek(await s.api.delete('/semaines/$semaine/plan/plats/${srv.id}') as Json);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(snack(t.semPlatRetire(srv.plat)));
  });
}
