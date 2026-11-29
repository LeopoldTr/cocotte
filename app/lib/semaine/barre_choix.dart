
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'avant_de_valider.dart';

// Collée en bas : où en est la sélection, et la seule action de l'écran.
class BarreChoix extends StatelessWidget {
  const BarreChoix(this.week, {super.key, required this.total, required this.enAttente, required this.validation, required this.onValider, this.onAnnuler});

  final Json week;
  final int total;
  final bool enAttente;
  final bool validation;
  final VoidCallback onValider;
  final VoidCallback? onAnnuler;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final apercu = week['apercu'] as Json?;
    final objectif = week['objectif'] as num;
    final budget = week['budget'] as num;
    final erreurs = textes(apercu?['erreurs'], bloquants: true);
    final style = theme.textTheme.titleSmall;
    // le coût est recalé sur les dépenses réelles des semaines passées (bc/calibrage.ts)
    final facteur = (week['calibrage']?['facteur'] as num?) ?? 1;
    final depasse = apercu != null && (apercu['cout'] as num) > budget;
    // duree_batch (le déroulé organisé) est ce qui compte ; session_min (bout à bout) reste pour un serveur plus ancien
    final dureeBatch = (apercu?['duree_batch'] ?? apercu?['session_min']) as num?;
    final maxMin = s.reglages['session_max_min'] as num?;
    final dureeDepassee = dureeBatch != null && maxMin != null && dureeBatch > maxMin;
    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (total == 0)
                Text(t.semChoisisDesRecettes('$objectif', eurosRond(budget.round())), style: style)
              else
                // les montants se mettent à jour à la réponse du serveur : on les estompe en attendant
                AnimatedOpacity(
                  opacity: enAttente ? 0.6 : 1,
                  duration: const Duration(milliseconds: 150),
                  child: Text.rich(
                    TextSpan(
                      style: style,
                      children: [
                        TextSpan(text: t.semTotalPortions('$total', '$objectif')),
                        if (apercu != null) ...[
                          if (apercu['couverts'] case final Json c) TextSpan(text: t.semRepasCouverts('${c['servis']}', '${c['total']}')),
                          const TextSpan(text: ' · '),
                          TextSpan(
                            text: depasse
                                ? t.semCoutDepasse(eurosRond((apercu['cout'] as num).round()), eurosRond(((apercu['cout'] as num) - budget).ceil()))
                                : t.semCoutBudget('${(apercu['cout'] as num).round()}', '${budget.round()}'),
                            style: depasse ? TextStyle(color: scheme.error) : null,
                          ),
                          if (dureeBatch != null) ...[
                            if (dureeDepassee)
                              WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: Icon(LucideIcons.triangleAlert, size: 16, color: scheme.error),
                                ),
                              ),
                            TextSpan(
                              text: dureeDepassee ? t.semDureeMax(duree(dureeBatch), duree(maxMin)) : t.semDureeBatch(duree(dureeBatch)),
                              style: dureeDepassee ? TextStyle(color: scheme.error) : null,
                            ),
                          ],
                          if (apercu['co2_portion'] case final num co2) TextSpan(text: t.semCo2Portion(decimal(co2, 1))),
                        ],
                      ],
                    ),
                  ),
                ),
              if (apercu != null && facteur != 1)
                Text(t.semCoutAjuste(decimal(facteur, 2)), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
              // le compte est écrit au-dessus : la barre ne fait que le montrer d'un coup d'œil
              if (total > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: ExcludeSemantics(child: LinearProgressIndicator(value: (total / objectif).clamp(0, 1).toDouble())),
                ),
              for (final e in erreurs) Padding(padding: const EdgeInsets.only(top: 4), child: Alerte(e)),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (onAnnuler != null) ...[TextButton(onPressed: onAnnuler, child: Text(t.annuler)), const SizedBox(width: 8)],
                  Expanded(
                    child: Semantics(
                      identifier: 'valider',
                      child: FilledButton(
                        // les erreurs affichées sont à corriger avant de valider (ingrédient exclu, plat qui ne se garde pas) ; le reste se voit dans la feuille
                        onPressed: total == 0 || validation || enAttente || erreurs.isNotEmpty ? null : () => avantDeValider(context, apercu, onValider),
                        child: Text(validation ? t.semValidation : t.semValider),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
