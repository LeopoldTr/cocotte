import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';

// Le pays du foyer, pour les produits de saison ; sans réponse, la France
class PaysChoix extends StatelessWidget {
  const PaysChoix({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final code = s.reglages['pays'] as String? ?? 'FR';
    return Semantics(
      key: const ValueKey('choix-pays'),
      identifier: 'choix-pays',
      button: true,
      child: Material(
        color: Teinte.pois.de(context),
        child: InkWell(
          onTap: () => _choisir(context, s, code),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 18, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.referentiel.pays[code] ?? context.t.orgPaysFrance, textScaler: echelleTitre(context), style: theme.textTheme.headlineSmall),
                      Text(context.t.orgPaysSaison, style: theme.textTheme.bodyLarge),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                const Icon(LucideIcons.pencil),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static void _choisir(BuildContext context, AppState s, String code) => showModalBottomSheet<void>(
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
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(nom, style: code == key ? Theme.of(sheet).textTheme.headlineSmall : Theme.of(sheet).textTheme.titleMedium),
                selected: code == key,
                trailing: code == key ? const Icon(LucideIcons.check) : null,
                onTap: () {
                  Navigator.pop(sheet);
                  run(context, () => s.regler({'pays': key}));
                },
              ),
            ),
        ],
      ),
    ),
  );
}
