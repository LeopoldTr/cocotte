import 'package:material_ui/material_ui.dart';

import '../core/bande.dart';
import '../core/cocotte.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';
import 'bandes.dart';

// Ce qui empêche de valider, avant tout le reste : qui, dans quel plat, et les deux sorties. Sans plat en cause, seulement le texte.
class BandeBlocage extends StatelessWidget {
  const BandeBlocage({super.key, required this.titre, required this.details, this.plat, this.onRetirer, this.onRemplacer});

  final String titre;
  final List<String> details;
  // la recette en cause
  final String? plat;
  final VoidCallback? onRetirer, onRemplacer;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final (fond, texte) = BandeEncre.couleurs(context);
    final id = texteAgrandi(context) ? null : plat;
    final mots = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(titre, textScaler: echelleTitre(context), style: theme.textTheme.headlineMedium?.copyWith(color: texte)),
        ),
        const SizedBox(height: 8),
        for (final d in details) Text(d, style: theme.textTheme.bodyLarge?.copyWith(color: texte)),
      ],
    );
    return Bande(
      couleur: fond,
      marge: EdgeInsets.zero,
      child: ClipRect(
        child: Stack(
          children: [
            if (id != null) Positioned(top: 4, right: -46, child: CocotteRecette(id, largeur: 200)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // la cocotte garde sa place à droite du texte
                  ConstrainedBox(constraints: BoxConstraints(minHeight: id == null ? 0 : 150), child: Padding(padding: EdgeInsets.only(right: id == null ? 0 : 142), child: mots)),
                  if (onRetirer != null) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        Semantics(
                          identifier: 'bloque-retirer',
                          child: FilledButton(style: FilledButton.styleFrom(backgroundColor: texte, foregroundColor: fond), onPressed: onRetirer, child: Text(t.semRetirerCePlat)),
                        ),
                        Semantics(
                          identifier: 'bloque-remplacer',
                          child: TextButton(
                            style: TextButton.styleFrom(foregroundColor: texte, minimumSize: const Size(64, 56), textStyle: theme.textTheme.titleLarge),
                            onPressed: onRemplacer,
                            child: Text(t.semRemplacer),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
