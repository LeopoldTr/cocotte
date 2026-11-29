import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/state.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';

// Le mémo libre du foyer sur une recette, façon Cookidoo « Ma note » : non daté, partagé par tout le
// foyer, replié sur une ligne dans l'en-tête de la fiche (sous tout onglet) pour garder l'en-tête léger.
class EncartMemo extends StatelessWidget {
  const EncartMemo({super.key, required this.recetteId, required this.memo});

  final String recetteId;
  final String memo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final s = AppScope.of(context);

    Future<void> editer() async {
      final controleur = TextEditingController(text: memo);
      var modifie = false;
      // retour arrière ou tap hors du dialogue : on ne perd une saisie non enregistrée qu'après confirmation
      Future<void> surFermeture(bool quitte, Object? _) async {
        if (quitte || !modifie) return;
        final abandonner = await showDialog<bool>(
          context: context,
          builder: (confirmation) => AlertDialog(
            title: Text(context.t.recMemoAbandonnerTitre),
            actions: [
              TextButton(onPressed: () => Navigator.pop(confirmation, false), child: Text(context.t.recMemoContinuer)),
              TextButton(onPressed: () => Navigator.pop(confirmation, true), child: Text(context.t.recMemoAbandonner)),
            ],
          ),
        );
        if (abandonner == true && context.mounted) Navigator.pop(context);
      }

      final valeur = await showDialog<String>(
        context: context,
        builder: (dialogue) => StatefulBuilder(
          builder: (dialogue, setDialogState) => PopScope(
            canPop: !modifie,
            onPopInvokedWithResult: surFermeture,
            child: AlertDialog(
              title: Text(context.t.recMemoTitre),
              content: TextField(
                controller: controleur,
                autofocus: true,
                maxLines: 4,
                maxLength: 2000,
                decoration: InputDecoration(hintText: context.t.recMemoAstuce),
                onChanged: (v) => setDialogState(() => modifie = v.trim() != memo),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogue), child: Text(context.t.annuler)),
                Semantics(identifier: 'memo-enregistrer', child: FilledButton(onPressed: () => Navigator.pop(dialogue, controleur.text.trim()), child: Text(context.t.enregistrer))),
              ],
            ),
          ),
        ),
      );
      if (valeur == null || valeur == memo || !context.mounted) return;
      await run(context, () async {
        await s.api.put('/recettes/$recetteId/memo', {'memo': valeur});
        await s.loadRecettes();
      });
    }

    if (memo.isEmpty) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Semantics(identifier: 'memo-ajouter', child: TextButton.icon(onPressed: editer, icon: const Icon(LucideIcons.plus, size: 18), label: Text(context.t.recMemoAjouter))),
      );
    }
    return Semantics(
      identifier: 'memo',
      button: true,
      child: InkWell(
        onTap: editer,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Icon(LucideIcons.pin, size: 18, color: scheme.tertiary),
              const SizedBox(width: 8),
              Expanded(child: Text(memo, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium)),
              Tooltip(message: context.t.recMemoModifier, child: Icon(LucideIcons.pencil, size: 18, color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}
