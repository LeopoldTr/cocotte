import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'bandes.dart';

// Collée en bas, à l'encre : où en est la sélection, et la seule action de l'écran.
class BarreChoix extends StatelessWidget {
  const BarreChoix(this.week, {super.key, required this.total, required this.plats, required this.enAttente, required this.validation, required this.aCorriger, required this.onValider, this.onAnnuler});

  final Json week;
  // les portions et les plats choisis, tels qu'affichés
  final int total, plats;
  final bool enAttente, validation;
  // ce qui manque avant de pouvoir valider ; null : rien
  final String? aCorriger;
  final VoidCallback onValider;
  final VoidCallback? onAnnuler;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    // claire : la barre du bas, à l'encre, s'en détache
    final fond = Teinte.pois.de(context), texte = theme.colorScheme.onSurface;
    final apercu = week['apercu'] as Json?;
    final objectif = week['objectif'] as num;
    final budget = week['budget'] as num;
    final cout = apercu?['cout'] as num?;
    // duree_batch (le déroulé organisé) est ce qui compte ; session_min (bout à bout) reste pour un serveur plus ancien
    final minutes = (apercu?['duree_batch'] ?? apercu?['session_min']) as num?;
    final maxMin = AppScope.of(context).reglages['session_max_min'] as num?;
    final couverts = apercu?['couverts'] as Json?;
    final compte = t.semPortionsSur('$total', '$objectif');
    final titre = total == 0 ? t.semChoisisDesPlats : (couverts == null ? compte : t.semRepasSur('${couverts['servis']}', '${couverts['total']}'));
    final details = total == 0
        ? [t.semObjectif(portionsDe(objectif), eurosRond(budget.round()))]
        : aCorriger != null
        ? [aCorriger!]
        : [
            [t.semPlats(plats), if (couverts != null && total != objectif) compte, if (cout != null) euros(cout)].join(', '),
            if (cout != null && cout > budget) t.semAuDessusBudget(eurosRond((cout - budget).ceil())),
            if (minutes != null && maxMin != null && minutes > maxMin) t.semTropLong(duree(minutes), duree(maxMin)),
          ];
    // ce qu'il faut corriger grise le bouton ; le reste se relit sur la page suivante
    final pret = total > 0 && !validation && !enAttente && aCorriger == null;
    final style = theme.textTheme.bodyMedium?.copyWith(color: texte, height: 1.25);
    final mots = AnimatedOpacity(
      // les montants se mettent à jour à la réponse du serveur : on les estompe en attendant
      opacity: enAttente ? .6 : 1,
      duration: const Duration(milliseconds: 150),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(titre, textScaler: echelleTitre(context), style: theme.textTheme.titleLarge?.copyWith(color: texte)),
          for (final d in details) Text(d, style: style),
        ],
      ),
    );
    final bouton = Semantics(
      identifier: 'valider',
      child: FilledButton(
        style: FilledButton.styleFrom(
          disabledBackgroundColor: Colors.transparent,
          disabledForegroundColor: texte.withValues(alpha: .75),
          side: pret ? null : BorderSide(color: texte.withValues(alpha: .75), width: 2),
        ),
        onPressed: pret ? onValider : null,
        child: Text(validation ? t.semValidation : t.semCEstBon),
      ),
    );
    final annuler = onAnnuler == null ? null : TextButton(style: TextButton.styleFrom(foregroundColor: texte), onPressed: onAnnuler, child: Text(t.annuler));
    return Material(
      color: fond,
      // un fil la sépare d'un plat vert juste au-dessus
      shape: Border(top: BorderSide(color: texte.withValues(alpha: .3))),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
          child: texteAgrandi(context) || annuler != null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    mots,
                    Row(spacing: 8, children: [?annuler, Expanded(child: bouton)]),
                  ],
                )
              : Row(spacing: 12, children: [Expanded(child: mots), bouton]),
        ),
      ),
    );
  }
}
