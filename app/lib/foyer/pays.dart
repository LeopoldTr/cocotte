import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/state.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';

// Le pays du foyer, pour les produits de saison ; sans réponse, la France
class PaysChoix extends StatelessWidget {
  const PaysChoix({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final code = s.reglages['pays'] as String?;
    final theme = Theme.of(context);
    return Semantics(
      key: const ValueKey('choix-pays'),
      identifier: 'choix-pays',
      button: true,
      child: Card.outlined(
        margin: EdgeInsets.zero,
        child: ListTile(
          title: Text(s.referentiel.pays[code ?? 'FR'] ?? context.t.orgPaysFrance),
          subtitle: Text(context.t.orgPaysSaison, style: theme.textTheme.bodySmall),
          trailing: const Icon(LucideIcons.chevronDown),
          onTap: () => showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            isScrollControlled: true,
            builder: (sheet) => DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.7,
              builder: (_, controller) => ListView(
                controller: controller,
                children: [
                  for (final MapEntry(:key, value: nom) in s.referentiel.pays.entries)
                    Semantics(
                      key: ValueKey('pays-$key'),
                      identifier: 'pays-$key',
                      child: ListTile(
                        title: Text(nom),
                        selected: (code ?? 'FR') == key,
                        trailing: (code ?? 'FR') == key ? const Icon(LucideIcons.check) : null,
                        onTap: () {
                          Navigator.pop(sheet);
                          run(context, () => s.regler({'pays': key}));
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
