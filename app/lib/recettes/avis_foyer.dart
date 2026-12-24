import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_600.dart';

import '../core/cocotte.dart';
import '../core/api.dart';
import '../core/state.dart';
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

// Le premier match du foyer, fêté une fois en pleine page, au moment où le dernier votant aime à son tour.
Future<void> feterMatch(BuildContext context, Json r) {
  final s = AppScope.of(context);
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => AppScope(state: s, child: _Match(r)),
    ),
  );
}

class _Match extends StatelessWidget {
  const _Match(this.r);

  final Json r;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final id = r['id'] as String;
    return Scaffold(
      backgroundColor: couleursDe(id).fond.de(context),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (_, c) {
                  // sur un grand écran la cocotte déborde des deux côtés ; jamais coupée au milieu de la page
                  final largeur = c.maxWidth * (c.maxHeight > 620 ? 1.5 : 1.14);
                  return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: c.maxHeight),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(height: Cocotte.hauteur(largeur) + 16, width: double.infinity, child: OverflowBox(maxWidth: double.infinity, maxHeight: double.infinity, child: CocotteRecette(id, largeur: largeur, angle: -24))),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                          child: Semantics(container: true, header: true, namesRoute: true, child: Text(context.t.recMatchTitre, textScaler: echelleTitre(context), style: theme.textTheme.displayMedium)),
                        ),
                        Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), child: Text(context.t.recMatchTexte(r['nom'] as String), style: theme.textTheme.bodyLarge)),
                      ],
                    ),
                  ),
                );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Semantics(identifier: 'match-ok', child: FilledButton(onPressed: () => Navigator.pop(context), child: Text(context.t.recSuper))),
            ),
          ],
        ),
      ),
    );
  }
}
