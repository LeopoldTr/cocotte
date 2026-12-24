import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_600.dart';

import '../core/cocotte.dart';
import '../core/api.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';

// Le match du foyer sur une recette : ❤ « du foyer » quand tous les membres avec téléphone l'aiment, « Marie aime » quand un seul ; rien sinon.
class BadgeFoyer extends StatelessWidget {
  const BadgeFoyer(this.r, {super.key});

  final Json r;

  @override
  Widget build(BuildContext context) {
    final avis = r['avis_foyer'];
    if (avis != 'match' && avis != 'a_convaincre') return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final match = avis == 'match';
    final aiment = [for (final a in List<Json>.from(r['avis'] ?? const [])) if (a['avis'] == 'aime') a['membre'] as String];
    final t = context.t;
    final texte = match ? t.recDuFoyer : (aiment.isEmpty ? t.recAimee : t.recAiment(aiment.join(', '), aiment.length));
    final couleur = match ? scheme.onPrimaryContainer : scheme.onTertiaryContainer;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: match ? scheme.primaryContainer : scheme.tertiaryContainer,
        shape: const RoundedRectangleBorder(borderRadius: Arrondi.petit),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(match ? LucideIcons600.heart : LucideIcons.heart, size: 14, color: couleur),
            Flexible(
              child: Text(
                texte,
                semanticsLabel: match ? t.recAimeeParFoyer : null,
                style: theme.textTheme.labelMedium?.copyWith(color: couleur),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Le premier match du foyer : Cocotte le fête une fois, au moment où le dernier votant aime à son tour.
Future<void> feterMatch(BuildContext context, Json r) => showDialog<void>(
  context: context,
  builder: (dialog) => AlertDialog(
    icon: const Cocotte.fermee(email: Email.framboise, largeur: 150),
    title: Text(context.t.recMatchTitre),
    content: Text(context.t.recMatchTexte(r['nom'] as String), textAlign: TextAlign.center),
    actions: [Semantics(identifier: 'match-ok', child: FilledButton(onPressed: () => Navigator.pop(dialog), child: Text(context.t.recSuper)))],
  ),
);
