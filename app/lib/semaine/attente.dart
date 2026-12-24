import 'package:material_ui/material_ui.dart';

import '../core/cocotte.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';

// La semaine pendant qu'elle se charge : ses bandes et des couvercles, à la place des plats. Immobile : la barre de progression dit que ça avance.
class SemaineEnAttente extends StatelessWidget {
  const SemaineEnAttente({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.t.semChargement,
    liveRegion: true,
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (final (i, teinte) in Teinte.values.indexed)
          ColoredBox(
            color: teinte.de(context),
            child: SizedBox(
              height: i == 0 ? 224 : 108,
              child: Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Cocotte.fermee(email: Email.values[i], largeur: i == 0 ? 240 : 112),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
