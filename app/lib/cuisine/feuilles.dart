import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../recettes/doses.dart';

// ce que les autres recettes prennent du même article : « 1 pour Gratin », à laisser de côté
String? partage(Json? rapport, String plat, String ingredient) {
  final ligne = List<Json>.from(rapport?['repartition'] ?? const []).where((r) => r['nom'] == ingredient).firstOrNull;
  if (ligne == null) return null;
  final autres = [for (final p in List<Json>.from(ligne['parts'])) if (p['id'] != plat) traduction.cuiPourRecette(p['quantite'] as String, p['recette'] as String)];
  return autres.isEmpty ? null : traduction.cuiLaisse(autres.join(', '));
}

// Tout ce qu'il faut sortir avant de commencer, chacun avec son dessin et sa quantité cuisinée, et ce qu'il faut laisser aux autres recettes.
// Sans la fiche (recette retirée de la bibliothèque) : les ingrédients du plat, déjà aux portions cuisinées.
Future<void> ouvrirIngredients(BuildContext context, Json plat, Json? recette, {required num facteur, required Json? rapport}) {
  final s = AppScope.of(context);
  final id = plat['id'] as String;
  final memo = recette?['memo'] as String? ?? '';
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: couleursDe(id).fond.de(context),
    builder: (sheet) => AppScope(
      state: s,
      child: SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Semantics(container: true, header: true, child: Text(sheet.t.cuiIngredientsPour(portionsDe(plat['portions'] as num)), textScaler: echelleTitre(sheet), style: Theme.of(sheet).textTheme.headlineSmall)),
            ),
            // le mémo du foyer, rappelé ici : « moins de sel », « doubler l'ail »...
            if (memo.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    const Icon(LucideIcons.pin, size: 22),
                    Expanded(child: Text(memo, style: Theme.of(sheet).textTheme.titleMedium)),
                  ],
                ),
              ),
            for (final l in List<Json>.from((recette ?? plat)['ingredients'] ?? const []))
              _ASortir(l, facteur: recette == null ? 1 : facteur, note: partage(rapport, id, l['nom'] as String)),
          ],
        ),
      ),
    ),
  );
}

class _ASortir extends StatelessWidget {
  const _ASortir(this.l, {required this.facteur, required this.note});

  final Json l;
  final num facteur;
  // ce qu'il faut laisser aux autres recettes quand l'article est partagé
  final String? note;

  @override
  Widget build(BuildContext context) {
    final article = AppScope.of(context).articles[l['nom']];
    final textes = Theme.of(context).textTheme;
    final dose = [
      quantite(l, facteur: facteur, gParCs: article?['g_par_cs']),
      if (l['unite'] == 'piece') if (article?['poids_piece'] case final num g) '× ${nombreCourt(g)} g',
    ].join(' ');
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 20, 4),
        child: Row(
          spacing: 14,
          children: [
            FoodIcon(l['nom'], size: 56),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(dose, textScaler: echelleTitre(context), style: textes.headlineSmall),
                  Text(l['nom'], style: textes.titleMedium),
                  if (note != null) Text(note!, style: textes.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
