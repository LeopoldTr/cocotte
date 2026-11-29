import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';

// L'empreinte carbone d'une portion, comparée aux repas de référence de l'ADEME, et ce qui n'est pas de saison
class EmpreinteCo2 extends StatelessWidget {
  const EmpreinteCo2(this.r, {super.key});

  final Json r;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final niveau = switch (r['co2_niveau']) {
      'faible' => t.recNiveauFaible,
      'eleve' => t.recNiveauEleve,
      _ => '',
    };
    final sans = List<String>.from(r['sans_co2'] ?? const []);
    final horsSaison = List<String>.from(r['hors_saison'] ?? const []);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${(sans.isEmpty ? t.recCo2Ligne : t.recCo2LigneMin)(decimal(r['co2_portion'] as num, 1))}$niveau',
            style: theme.textTheme.bodyMedium,
          ),
          Text(t.recCo2Reperes, style: muted),
          if (sans.isNotEmpty) Text(t.recCo2SansValeur(sans.join(', ')), style: muted),
          if (horsSaison.isNotEmpty) ...[
            Text(t.recCo2HorsSaison(horsSaison.join(', ')), style: muted),
            // Agribalyse donne une moyenne sur l'année : la serre chauffée ou l'import d'hiver n'y sont pas
            Text(
              t.recCo2Moyenne,
              style: muted,
            ),
          ],
        ],
      ),
    );
  }
}
