import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/state.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../recettes/recette_widgets.dart';

Future<void> _feuille(BuildContext context, List<Widget> Function(BuildContext sheet) enfants, {EdgeInsets padding = const EdgeInsets.fromLTRB(16, 0, 16, 16)}) {
  final s = AppScope.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => AppScope(
      state: s,
      child: SafeArea(child: ListView(shrinkWrap: true, padding: padding, children: enfants(sheet))),
    ),
  );
}

// ce que les autres recettes prennent du même article : « 1 pour Gratin », à laisser de côté
String? partage(Json? rapport, String plat, String ingredient) {
  final ligne = List<Json>.from(rapport?['repartition'] ?? const []).where((r) => r['nom'] == ingredient).firstOrNull;
  if (ligne == null) return null;
  final autres = [for (final p in List<Json>.from(ligne['parts'])) if (p['id'] != plat) traduction.cuiPourRecette(p['quantite'] as String, p['recette'] as String)];
  return autres.isEmpty ? null : traduction.cuiLaisse(autres.join(', '));
}

// Tout ce qu'il faut sortir avant de commencer, chacun avec son icône et sa quantité cuisinée, et ce qu'il faut laisser aux autres recettes.
// Sans la fiche (recette retirée de la bibliothèque) : les ingrédients du plat, déjà aux portions cuisinées.
Future<void> ouvrirIngredients(BuildContext context, Json plat, Json? recette, {required num facteur, required Json? rapport}) => _feuille(
  context,
  (sheet) => [
    Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(sheet.t.cuiIngredientsPour(portionsDe(plat['portions'] as num)), style: Theme.of(sheet).textTheme.titleMedium),
    ),
    // le mémo du foyer, rappelé ici : « moins de sel », « doubler l'ail »...
    if ((recette?['memo'] as String? ?? '').isNotEmpty)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(LucideIcons.pin, size: 18, color: Theme.of(sheet).colorScheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(child: Text(recette!['memo'] as String, style: Theme.of(sheet).textTheme.bodyLarge)),
          ],
        ),
      ),
    for (final l in List<Json>.from((recette ?? plat)['ingredients'] ?? const []))
      LigneIngredient(l, facteur: recette == null ? 1 : facteur, note: partage(rapport, plat['id'] as String, l['nom'] as String)),
  ],
);
