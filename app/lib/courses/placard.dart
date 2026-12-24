import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'rayon.dart';

// Avant de partir : ce que les recettes prennent au placard. Toucher ce qui manque l'envoie dans la liste ; replié, il tient sur deux lignes.
class BandePlacard extends StatefulWidget {
  const BandePlacard({super.key, required this.placard, required this.onManque});

  final List<Json> placard;
  final void Function(Json) onManque;

  @override
  State<BandePlacard> createState() => _BandePlacardState();
}

class _BandePlacardState extends State<BandePlacard> {
  bool ouvert = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Semantics(container: true, header: true, child: Text(t.couPlacardVerifie, textScaler: echelleTitre(context), style: theme.textTheme.titleLarge)),
            ),
            DessinsADeplier(identifier: 'placard', noms: [for (final p in widget.placard) p['nom'] as String], texte: t.couPlacardNombre(widget.placard.length), ouvert: ouvert, onTap: () => setState(() => ouvert = !ouvert)),
            if (ouvert) ...[
              Padding(padding: const EdgeInsets.fromLTRB(20, 2, 20, 6), child: Text(t.couPlacardAide, style: theme.textTheme.bodyMedium)),
              for (final p in widget.placard) _Ligne(p, onTap: () => widget.onManque(p)),
            ],
          ],
        ),
      ),
    );
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne(this.p, {required this.onTap});

  final Json p;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final nom = p['nom'] as String;
    final ref = AppScope.of(context).referentiel;
    final verifier = [for (final a in List<String>.from(p['verifier'] ?? const [])) ref.allergene(a)].join(', ');
    return MergeSemantics(
      child: Semantics(
        key: ValueKey('placard-${repere(nom)}'),
        identifier: 'placard-${repere(nom)}',
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 20, 4),
            child: Row(
              spacing: 12,
              children: [
                FoodIcon(nom, size: 52),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(nom, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                      Text((p['quantite'] ?? p['achat']) as String, style: theme.textTheme.bodyMedium),
                      if (verifier.isNotEmpty) Semantics(label: t.couEtiquetteLu(verifier), excludeSemantics: true, child: Mention(t.couEtiquetteDe(verifier))),
                    ],
                  ),
                ),
                Icon(LucideIcons.plus, semanticLabel: t.couAjouterListe),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
