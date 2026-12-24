import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme.dart';
import '../core/cocotte.dart';
import '../core/api.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../courses/depense.dart';

// L'objectif du mois, comme une quête : chaque semaine tient dans son budget, d'après la dépense notée après les courses.
class ObjectifDuMois extends StatefulWidget {
  const ObjectifDuMois({super.key, required this.cle});

  // valider une semaine ou noter sa dépense change le bilan : la carte se recharge quand cette clé change
  final String cle;

  @override
  State<ObjectifDuMois> createState() => _ObjectifDuMoisState();
}

class _ObjectifDuMoisState extends State<ObjectifDuMois> {
  Future<dynamic>? bilan;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    bilan ??= AppScope.of(context).api.get('/progression');
  }

  void recharger() {
    final suivant = AppScope.of(context).api.get('/progression');
    setState(() {
      bilan = suivant;
    });
  }

  @override
  void didUpdateWidget(ObjectifDuMois old) {
    super.didUpdateWidget(old);
    if (old.cle != widget.cle) recharger();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: bilan,
    // secondaire : sans réseau ou en chargement, la page du foyer reste la même
    builder: (context, snap) => snap.hasData ? _Carte(snap.data as Json, onNote: recharger) : const SizedBox(),
  );
}

class _Carte extends StatelessWidget {
  const _Carte(this.b, {required this.onNote});

  final Json b;
  final VoidCallback onNote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final encre = theme.textTheme.labelLarge?.copyWith(color: scheme.onTertiaryContainer);
    final objectif = b['objectif'] as int;
    final tenues = b['dans_budget'] as int;
    final marge = b['marge'] as num;
    final semaines = List<Json>.from(b['semaines']);
    final aNoter = semaines.where((w) => w['etat'] == 'a_renseigner').firstOrNull;
    final renseignees = semaines.any((w) => w['depense'] != null);
    return Card(
      color: scheme.tertiaryContainer,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              children: [
                Expanded(child: Semantics(header: true, child: Text(context.t.progObjectif, style: theme.textTheme.titleMedium?.copyWith(color: scheme.onTertiaryContainer)))),
                if (tenues >= objectif) const Cocotte.fermee(email: Email.sapin, largeur: 48),
              ],
            ),
            Text(context.t.progSemainesDansBudget(tenues, objectif), style: encre),
            Semantics(
              label: context.t.progSemainesDansBudgetLu(tenues, objectif),
              excludeSemantics: true,
              child: Row(
                children: [
                  for (final (i, w) in semaines.indexed) ...[
                    if (i > 0) Expanded(child: Divider(thickness: 3, color: scheme.onTertiaryContainer.withValues(alpha: .25))),
                    _Jalon(w['etat'] as String),
                  ],
                ],
              ),
            ),
            if (renseignees || aNoter != null)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (renseignees) _Gain(Picto.budget, marge >= 0 ? context.t.progSousBudget(euros(marge)) : context.t.progAuDessusBudget(euros(-marge))),
                  if (aNoter != null)
                    Semantics(
                      identifier: 'noter-depense',
                      child: TextButton(
                        style: TextButton.styleFrom(foregroundColor: scheme.onTertiaryContainer),
                        onPressed: () async {
                          if (await saisirDepense(context, semaine: aNoter['semaine'] as String)) onNote();
                        },
                        child: Text(context.t.progNoterDepense(dateSemaine(aNoter['semaine'] as String))),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

// une semaine du mois : tenue, dépassée, à noter, ou pas encore planifiée
class _Jalon extends StatelessWidget {
  const _Jalon(this.etat);

  final String etat;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (fond, icone, encre) = switch (etat) {
      'dans_budget' => (scheme.primary, LucideIcons.check, scheme.onPrimary),
      'hors_budget' => (scheme.error, LucideIcons.x, scheme.onError),
      'a_renseigner' => (scheme.surfaceContainerLowest, LucideIcons.pencil, scheme.onTertiaryContainer),
      _ => (scheme.surfaceContainerLowest, null, null),
    };
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fond,
        border: icone == null ? Border.all(color: scheme.onTertiaryContainer.withValues(alpha: .25), width: 3) : null,
      ),
      child: icone == null ? null : Icon(icone, size: 16, color: encre),
    );
  }
}

class _Gain extends StatelessWidget {
  const _Gain(this.picto, this.texte);

  final Picto picto;
  final String texte;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: ShapeDecoration(color: theme.colorScheme.surfaceContainerLowest, shape: const StadiumBorder()),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
        child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [PictoImage(picto, taille: 20), Flexible(child: Text(texte, style: theme.textTheme.labelLarge))]),
      ),
    );
  }
}
