import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';
import 'session.dart';

// Toutes les recettes de la session, toujours sous les yeux : où chacune en est, ce qui cuit, où est l'autre cuisinier ; un toucher change de recette.
class BandeRecettes extends StatefulWidget {
  const BandeRecettes({super.key, required this.a, required this.actif, required this.onChoisir, this.quand});

  final Avancee a;
  final String actif;
  final void Function(String id) onChoisir;
  // « mardi soir » pour une recette cuisinée le soir de son jour, null pour la session
  final String? Function(Json plat)? quand;

  @override
  State<BandeRecettes> createState() => _BandeRecettesState();
}

class _BandeRecettesState extends State<BandeRecettes> {
  final _actif = GlobalKey();

  // la recette en cours reste visible quand elle change (lancer une cuisson, arrêter un minuteur)
  void _montrer() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final c = _actif.currentContext;
    if (c != null && c.mounted) Scrollable.ensureVisible(c, alignment: .5, duration: const Duration(milliseconds: 200));
  });

  @override
  void initState() {
    super.initState();
    _montrer();
  }

  @override
  void didUpdateWidget(BandeRecettes old) {
    super.didUpdateWidget(old);
    if (old.actif != widget.actif) _montrer();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a;
    return Semantics(
      identifier: 'cuisine-recettes',
      container: true,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
        child: Row(
          children: [
            for (final (idx, p) in a.plats.indexed)
              Padding(
                key: p['id'] == widget.actif ? _actif : null,
                padding: const EdgeInsets.only(right: 8),
                child: _Recette(a, p, idx, quand: widget.quand?.call(p), selectionnee: p['id'] == widget.actif, onTap: () => widget.onChoisir(p['id'] as String)),
              ),
          ],
        ),
      ),
    );
  }
}

class _Recette extends StatelessWidget {
  const _Recette(this.a, this.p, this.idx, {this.quand, required this.selectionnee, required this.onTap});

  final Avancee a;
  final Json p;
  final int idx;
  final String? quand;
  final bool selectionnee;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final id = p['id'] as String;
    final etapes = a.etapesDe(id);
    final faites = etapes.where(a.fait).length;
    final finie = etapes.isNotEmpty && faites == etapes.length;
    final cuit = a.minuteurs.any((m) => m['plat'] == id && DateTime.parse(m['fin'] as String).isAfter(a.maintenant));
    final avec = !finie && a.recetteDeLautre == id ? a.nomDeLautre : null;
    final encre = selectionnee ? scheme.onSecondaryContainer : scheme.onSurface;
    final t = context.t;
    final label = [
      p['nom'] as String,
      ?quand,
      finie ? t.cuiBandeTerminee : t.cuiBandeEtapes(faites, etapes.length),
      if (cuit) t.cuiBandeMinuteur,
      if (avec != null) t.cuiBandeAvec(avec),
    ].join(', ');
    return Semantics(
      key: ValueKey('cuisine-recette-${idx + 1}'),
      identifier: 'cuisine-recette-${idx + 1}',
      button: true,
      selected: selectionnee,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: selectionnee ? scheme.secondaryContainer : scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: Arrondi.moyen,
          side: BorderSide(color: selectionnee ? scheme.primary : scheme.outlineVariant, width: selectionnee ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: Arrondi.moyen,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, maxWidth: 200),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (finie)
                    Icon(LucideIcons.circleCheck, size: 22, color: scheme.primary)
                  else
                    SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(value: etapes.isEmpty ? 0 : faites / etapes.length, strokeWidth: 4, backgroundColor: scheme.surfaceContainerHighest),
                    ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          p['nom'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: (selectionnee ? theme.textTheme.titleSmall : theme.textTheme.bodyMedium)?.copyWith(color: encre),
                        ),
                        if (quand case final q?) Text(q, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelSmall?.copyWith(color: encre)),
                      ],
                    ),
                  ),
                  if (cuit) ...[const SizedBox(width: 6), Icon(LucideIcons.timer, size: 18, color: encre)],
                  if (avec != null) ...[
                    const SizedBox(width: 6),
                    CircleAvatar(
                      radius: 11,
                      backgroundColor: scheme.tertiaryContainer,
                      child: Text(avec.characters.first.toUpperCase(), style: theme.textTheme.labelMedium?.copyWith(color: scheme.onTertiaryContainer)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
