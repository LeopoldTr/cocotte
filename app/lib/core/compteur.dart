import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

// Une valeur qui se règle d'un cran : la phrase en grand (« Pour 4 parts »), moins et plus au bout ; TalkBack relit la phrase à chaque cran.
class Compteur extends StatelessWidget {
  const Compteur(this.texte, {super.key, required this.id, required this.moins, required this.plus, required this.onMoins, required this.onPlus, this.style});

  final String texte;
  final String id;
  // ce que font les deux boutons, pour TalkBack
  final String moins, plus;
  final VoidCallback? onMoins, onPlus;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final encre = theme.colorScheme.onSurface;
    return Row(
      children: [
        Expanded(
          child: Semantics(
            identifier: id,
            liveRegion: true,
            child: Text(texte, textScaler: echelleTitre(context), style: style ?? theme.textTheme.headlineSmall),
          ),
        ),
        Semantics(
          key: ValueKey('$id-moins'),
          identifier: '$id-moins',
          child: IconButton(tooltip: moins, color: encre, icon: const Icon(LucideIcons.minus, size: 28), onPressed: onMoins),
        ),
        Semantics(
          key: ValueKey('$id-plus'),
          identifier: '$id-plus',
          child: IconButton(tooltip: plus, color: encre, icon: const Icon(LucideIcons.plus, size: 28), onPressed: onPlus),
        ),
      ],
    );
  }
}
