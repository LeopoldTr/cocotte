import 'dart:math';

import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/bande.dart';
import '../core/cocotte.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../courses/depense.dart';
import '../l10n/l10n.dart';
import '../semaine/bandes.dart' show texteAgrandi;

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
    final t = context.t;
    final objectif = b['objectif'] as int;
    final tenues = b['dans_budget'] as int;
    final marge = b['marge'] as num;
    final semaines = List<Json>.from(b['semaines']);
    final aNoter = semaines.where((w) => w['etat'] == 'a_renseigner').firstOrNull;
    final renseignees = semaines.any((w) => w['depense'] != null);
    final mois = DateFormat.MMMM(langue).format(DateTime.parse('${b['mois']}-01'));
    final detail = theme.textTheme.titleSmall?.copyWith(fontSize: 16, fontWeight: FontWeight.w600);
    final pots = Semantics(
      label: t.progSemainesDansBudgetLu(tenues, objectif),
      excludeSemantics: true,
      child: _Pots([for (final w in semaines) w['etat'] as String]),
    );
    final textes = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(t.foyCouvercle(tenues, objectif), style: detail),
        if (renseignees) Text(marge >= 0 ? t.progSousBudget(euros(marge)) : t.progAuDessusBudget(euros(-marge)), style: detail?.copyWith(fontWeight: FontWeight.w800)),
      ],
    );
    return Bande(
      couleur: Teinte.lavande.de(context),
      marge: const EdgeInsets.fromLTRB(20, 12, 0, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Padding(padding: const EdgeInsets.only(right: 20), child: Semantics(container: true, header: true, child: Text(t.foyMoisBudget(majuscule(mois)), textScaler: echelleTitre(context), style: theme.textTheme.headlineSmall))),
          if (texteAgrandi(context)) ...[
            Padding(padding: const EdgeInsets.only(right: 20), child: textes),
            pots,
          ] else
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 158, child: textes), const SizedBox(width: 8), Expanded(child: pots)]),
          if (aNoter != null)
            Align(
              alignment: Alignment.centerLeft,
              // la semaine à noter se lit en entier ; à l'écran, la première qui attend suffit
              child: MergeSemantics(
                child: Semantics(
                  tooltip: t.foyNoterDepenseDu(dateSemaine(aNoter['semaine'] as String)),
                  child: LienSouligne(
                    t.foyNoterDepense,
                    id: 'noter-depense',
                    onTap: () async {
                      if (await saisirDepense(context, semaine: aNoter['semaine'] as String)) onNote();
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// Une cocotte par semaine du mois : couvercle posé quand elle a tenu dans son budget, marquée d'une croix quand elle l'a dépassé, d'un crayon quand sa dépense manque.
class _Pots extends StatelessWidget {
  const _Pots(this.etats);

  final List<String> etats;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      // la dernière sort un peu de l'écran
      const largeur = 86.0;
      final pas = min(64.0, (c.maxWidth - largeur + 16) / max(1, etats.length - 1));
      return SizedBox(
        height: Cocotte.hauteur(largeur) + 26,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final (i, etat) in etats.indexed)
              Positioned(
                left: i * pas,
                top: i.isOdd ? 26 : 0,
                child: etat == 'dans_budget'
                    ? Cocotte.fermee(email: Email.framboise, largeur: largeur, angle: -18 + i * 30)
                    : Cocotte(
                        email: Email.framboise,
                        largeur: largeur,
                        angle: -18 + i * 30,
                        contenu: switch (etat) {
                          'hors_budget' => const _Marque(LucideIcons.x),
                          'a_renseigner' => const _Marque(LucideIcons.pencil),
                          _ => null,
                        },
                      ),
              ),
          ],
        ),
      );
    },
  );
}

class _Marque extends StatelessWidget {
  const _Marque(this.icone);

  final IconData icone;

  @override
  Widget build(BuildContext context) => ColoredBox(color: creme, child: Center(child: Icon(icone, size: 24, color: encre)));
}
