import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/bande.dart';
import '../core/cocotte.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';

// La cuisine finie : une bande par plat, sa cocotte fermée et ses étiquettes, au frigo jusqu'à telle date ou au congélateur.
class SessionTerminee extends StatelessWidget {
  const SessionTerminee(this.plats, this.etiquettes, {super.key});

  final List<Json> plats, etiquettes;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final textes = Theme.of(context).textTheme;
    final parPlat = {for (final e in etiquettes) e['plat']: e};
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Semantics(container: true, header: true, child: Text(t.cuiSessionTerminee, textScaler: echelleTitre(context), style: textes.displaySmall)),
              Text(t.cuiRangerTexte, style: textes.bodyLarge),
            ],
          ),
        ),
        for (final p in plats) _PlatRange(p, etiquette: parPlat[p['id']]),
      ],
    );
  }
}

class _PlatRange extends StatelessWidget {
  const _PlatRange(this.plat, {required this.etiquette});

  final Json plat;
  final Json? etiquette;

  @override
  Widget build(BuildContext context) {
    final textes = Theme.of(context).textTheme;
    final id = plat['id'] as String;
    return MergeSemantics(
      child: Bande(
        couleur: couleursDe(id).fond.de(context),
        marge: const EdgeInsets.fromLTRB(12, 14, 20, 14),
        child: Row(
          spacing: 14,
          children: [
            CocotteRecette(id, largeur: 96, fermee: true),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(plat['nom'] as String, textScaler: echelleTitre(context), style: textes.titleLarge),
                  // la date limite, en jaune comme partout
                  if (etiquette?['frigo'] case final String frigo)
                    ColoredBox(
                      color: Limite.fond,
                      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), child: Text(frigo, style: textes.titleSmall?.copyWith(color: Limite.texte))),
                    ),
                  if (etiquette?['congelateur'] case final String congele) Text(congele, style: textes.titleSmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
