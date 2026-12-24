import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/cocotte.dart';
import '../core/grand_champ.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';

// Le mémo libre du foyer sur une recette, façon Cookidoo « Ma note » : non daté, partagé par tout le
// foyer, replié sur une ligne dans l'en-tête de la fiche (sous tout onglet) pour garder l'en-tête léger.
class EncartMemo extends StatelessWidget {
  const EncartMemo({super.key, required this.recetteId, required this.nom, required this.memo});

  final String recetteId, nom, memo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = AppScope.of(context);

    Future<void> editer() async {
      final valeur = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => AppScope(state: s, child: _PageMemo(recetteId, nom: nom, memo: memo)),
        ),
      );
      if (valeur == null || valeur == memo || !context.mounted) return;
      await run(context, () async {
        await s.api.put('/recettes/$recetteId/memo', {'memo': valeur});
        await s.loadRecettes();
      });
    }

    if (memo.isEmpty) return LienSouligne(context.t.recMemoAjouter, id: 'memo-ajouter', onTap: editer);
    return Semantics(
      identifier: 'memo',
      button: true,
      child: InkWell(
        onTap: editer,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(child: Text(memo, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium?.copyWith(decoration: TextDecoration.underline, decorationThickness: 2))),
              const SizedBox(width: 8),
              Tooltip(message: context.t.recMemoModifier, child: const Icon(LucideIcons.pencil, size: 20)),
            ],
          ),
        ),
      ),
    );
  }
}

// Le mémo en pleine page ; une saisie non enregistrée ne se perd qu'après confirmation.
class _PageMemo extends StatefulWidget {
  const _PageMemo(this.recetteId, {required this.nom, required this.memo});

  final String recetteId, nom, memo;

  @override
  State<_PageMemo> createState() => _PageMemoState();
}

class _PageMemoState extends State<_PageMemo> {
  late final controller = TextEditingController(text: widget.memo);

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return PopScope(
      canPop: controller.text.trim() == widget.memo,
      onPopInvokedWithResult: (quitte, _) async {
        if (quitte) return;
        final abandonner = await confirmer(context, titre: t.recMemoAbandonnerTitre, texte: t.recMemoAbandonnerTexte, action: t.recMemoAbandonner, garder: t.recMemoContinuer);
        if (abandonner && context.mounted) Navigator.pop(context);
      },
      child: PageQuestion(
        titre: t.recMemoQuestion,
        fond: couleursDe(widget.recetteId).fond,
        cocotte: CocotteRecette(widget.recetteId, largeur: 210, angle: -30),
        enfants: [
          Text(widget.nom, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          GrandChamp(controller: controller, label: t.recMemoTitre, id: 'memo-champ', indice: t.recMemoAstuce, lignes: 6, longueurMax: 2000, onChanged: (_) => setState(() {})),
        ],
        action: Semantics(identifier: 'memo-enregistrer', child: FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: Text(t.enregistrer))),
      ),
    );
  }
}
