
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/pictos.dart';
import '../l10n/l10n.dart';

// Avant de valider : les contrôles du provisoire, puis ce que la validation déclenche.
void avantDeValider(BuildContext context, Json? apercu, VoidCallback onValider) {
  final t = context.t;
  final controles = List<Json>.from(apercu?['controles'] ?? const []);
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      builder: (_, controller) {
        final theme = Theme.of(sheet);
        // le bouton reste en bas de la feuille, visible sans faire défiler les contrôles
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                controller: controller,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(t.semAvantDeValider, style: theme.textTheme.titleLarge),
                  ),
                  for (final c in controles)
                    ListTile(
                      leading: Icon(c['ok'] == true ? LucideIcons.circleCheck : LucideIcons.triangleAlert, color: c['ok'] == true ? theme.colorScheme.primary : theme.colorScheme.tertiary),
                      title: Text(c['titre'] as String),
                      subtitle: (c['detail'] as String?)?.isNotEmpty == true ? Text(c['detail'] as String) : null,
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 4),
                    child: Text(t.semCeQuiVaSePasser, style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                  ListTile(leading: const PictoImage(Picto.courses), title: Text(t.semListeCoursesTout)),
                  ListTile(leading: const PictoImage(Picto.toque), title: Text(t.semDerouleTout)),
                  ListTile(leading: const PictoImage(Picto.rappel), title: Text(t.semRappelsDecongelation)),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Semantics(
                  identifier: 'valider-semaine',
                  child: FilledButton(
                    onPressed: () {
                      Navigator.pop(sheet);
                      onValider();
                    },
                    child: Text(t.semValiderSemaine),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
