import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';

// Quand une recette choisie est cuisinée : à la session, ou le soir d'un jour de la semaine (séjour où l'on cuisine chaque soir).
class JourCuisson extends StatelessWidget {
  const JourCuisson(this.week, {super.key, required this.nom, required this.jour, required this.onJour, required this.maintenant});

  final Json week;
  final String nom;
  // le jour de la semaine (1 lundi … 7 dimanche), null pour la session : il suit le plan quand le jour de session change
  final int? jour;
  final void Function(int? jour) onJour;
  // un soir déjà passé (21 h passées le jour même, comme le premier repas servi du serveur) ne se propose plus
  final DateTime maintenant;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final encre = theme.colorScheme.primary;
    final j = jour;
    final aujourdhui = DateTime(maintenant.year, maintenant.month, maintenant.day);
    bool passe(int d) {
      final date = dateDuJour(week, d);
      return date.isBefore(aujourdhui) || (date == aujourdhui && maintenant.hour >= 21);
    }
    return Semantics(
      key: ValueKey('jour-cuisson-$nom'),
      identifier: 'jour-cuisson-${repere(nom)}',
      child: PopupMenuButton<int>(
        tooltip: t.semCuissonQuand(nom),
        initialValue: j ?? 0,
        // 0 : la session ; PopupMenuButton ne rend pas null à onSelected
        onSelected: (choisi) => onJour(choisi == 0 ? null : choisi),
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 0,
            child: Semantics(identifier: 'cuisson-session', child: Text(t.semCuissonALaSession)),
          ),
          for (var d = 1; d <= 7; d++)
            PopupMenuItem(
              value: dateDuJour(week, d).weekday,
              enabled: !passe(d),
              child: Semantics(
                key: ValueKey('cuisson-$d'),
                identifier: 'cuisson-${jourId(week, d)}',
                child: Text(t.jourSoir(nomDuJour(week, d))),
              ),
            ),
        ],
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(j == null ? LucideIcons.cookingPot : LucideIcons.moon, size: 18, color: encre),
                const SizedBox(width: 8),
                Flexible(child: Text(j == null ? t.semCuissonSession : t.semCuissonSoir(jours[j - 1]), style: theme.textTheme.labelLarge?.copyWith(color: encre))),
                Icon(LucideIcons.chevronDown, size: 18, color: encre),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
