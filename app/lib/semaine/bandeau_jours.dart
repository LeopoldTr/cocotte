import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';

// Les 7 jours du plan en bandeau, du lendemain de la session à la veille de la suivante : le jour choisi se lit en dessous ; aujourd'hui cerclé, les jours passés atténués, un point s'il y a un repas.
class BandeauJours extends StatelessWidget {
  const BandeauJours({super.key, required this.debut, required this.choisi, required this.aujourdhui, required this.avecRepas, required this.onChoisir});

  // jour 1 du plan
  final DateTime debut;
  final int choisi;
  // 0 : aujourd'hui n'est pas dans ce plan
  final int aujourdhui;
  final Set<int> avecRepas;
  final ValueChanged<int> onChoisir;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var j = 1; j <= 7; j++)
        Expanded(
          child: _Jour(
            jour: j,
            date: DateTime(debut.year, debut.month, debut.day + j - 1),
            choisi: j == choisi,
            aujourdhui: j == aujourdhui,
            passe: j < aujourdhui,
            avecRepas: avecRepas.contains(j),
            onTap: () => onChoisir(j),
          ),
        ),
    ],
  );
}

class _Jour extends StatelessWidget {
  const _Jour({required this.jour, required this.date, required this.choisi, required this.aujourdhui, required this.passe, required this.avecRepas, required this.onTap});

  final int jour;
  final DateTime date;
  final bool choisi, aujourdhui, passe, avecRepas;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // passé : onSurfaceVariant garde 4,5:1 tout en reculant derrière les jours à venir
    final nom = jours[date.weekday - 1];
    final encre = choisi ? scheme.onPrimary : (aujourdhui ? scheme.primary : (passe ? scheme.onSurfaceVariant : scheme.onSurface));
    return Semantics(
      key: ValueKey('jour-${joursId[date.weekday - 1]}'),
      identifier: 'jour-${joursId[date.weekday - 1]}',
      button: true,
      selected: choisi,
      label: '${majuscule(nom)} ${jourDuMois(date)}${aujourdhui ? context.t.semLabelAujourdhui : ''}${avecRepas ? '' : context.t.semLabelRien}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: Arrondi.moyen,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              Text(nom[0].toUpperCase(), style: theme.textTheme.labelMedium?.copyWith(color: passe ? scheme.onSurfaceVariant : scheme.onSurface)),
              const SizedBox(height: 4),
              Container(
                // minimum, pas fixe : à 200 % de texte le cercle grandit avec le numéro
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                padding: const EdgeInsets.all(4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: choisi ? scheme.primary : null,
                  border: aujourdhui && !choisi ? Border.all(color: scheme.primary, width: 2) : null,
                ),
                child: Text(
                  '${date.day}',
                  style: theme.textTheme.titleMedium?.copyWith(color: encre, fontWeight: choisi || aujourdhui ? FontWeight.w800 : (passe ? FontWeight.w400 : null)),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(shape: BoxShape.circle, color: avecRepas ? (passe ? scheme.outline : scheme.secondary) : null),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
