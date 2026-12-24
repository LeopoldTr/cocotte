
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../core/cocotte.dart';
import '../core/api.dart';
import '../core/pictos.dart';
import '../l10n/l10n.dart';

// Une par plat : à consommer avant telle date au frigo, ou congelé depuis telle date.
class EtiquettesSession extends StatelessWidget {
  const EtiquettesSession(this.etiquettes, {super.key});

  final List<Json> etiquettes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Semantics(header: true, child: Text(context.t.cuiEtiquettes, style: theme.textTheme.titleMedium)),
          ),
          for (final e in etiquettes)
            ListTile(
              leading: const PictoImage(Picto.etiquette),
              title: Text(e['nom']),
              subtitle: Text([if (e['frigo'] != null) e['frigo'], if (e['congelateur'] != null) e['congelateur']].join('\n')),
            ),
        ],
      ),
    );
  }
}

// Ce qu'il reste à faire une fois la cuisine finie : vérifier le frigo et le congélateur plutôt qu'une simple coche.
class SessionTerminee extends StatelessWidget {
  const SessionTerminee({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Cocotte.fermee(email: Email.sapin, largeur: 130),
            const SizedBox(height: 8),
            Semantics(header: true, child: Text(context.t.cuiSessionTerminee, style: theme.textTheme.headlineSmall)),
            const SizedBox(height: 4),
            Text(
              context.t.cuiRangerTexte,
              style: theme.textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}
