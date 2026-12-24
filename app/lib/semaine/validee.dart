import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../courses/depense.dart';
import '../cuisine/carte_session.dart';
import '../l10n/l10n.dart';
import 'aujourdhui.dart';
import 'bandeau_jours.dart';
import 'jour.dart';
import 'noter.dart';
import 'semaine_page.dart';

// Après validation : la semaine en calendrier, un jour à la fois (aujourd'hui d'abord), les autres au glissé ou d'un toucher dans le bandeau.
class Validee extends StatefulWidget {
  const Validee(this.week, {super.key, this.onModifier, this.lecture = false, this.onRevenir});

  final Json week;
  // absent (navigation vers une semaine passée/future) : pas de sélection à modifier
  final VoidCallback? onModifier;
  // semaine affichée différente de la cible : ses plats et nos avis seulement, avec un bouton pour revenir
  final bool lecture;
  final VoidCallback? onRevenir;

  @override
  State<Validee> createState() => _ValideeState();
}

class _ValideeState extends State<Validee> {
  int? choisi;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final week = widget.week;
    final menu = week['menu'] as Json;

    // une autre semaine que la cible : ses plats et nos avis, pas le planning jour par jour
    if (widget.lecture) {
      return ListView(
        padding: sousLaBarre(context, const EdgeInsets.fromLTRB(16, 8, 16, 16)),
        children: [
          PlatsDeLaSemaine(week['semaine'] as String, List<Json>.from(menu['plats'])),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(identifier: 'revenir-semaine', child: TextButton.icon(icon: const Icon(LucideIcons.undo2), label: Text(context.t.semRevenir), onPressed: widget.onRevenir)),
          ),
        ],
      );
    }

    // jour du plan d'aujourd'hui, 0 hors du plan
    final aujourdhui = jourDuPlan(week, s.maintenant) ?? 0;
    final jour = choisi ?? max(aujourdhui, 1);
    final avecRepas = {for (final srv in planning(week['rapport'] as Json?)) srv.jour};
    // une allergie déclarée après la validation, ou un allergène écrit dans une recette : à lire avant de cuisiner
    final allergies = List<Json>.from(week['rapport']?['errors'] ?? const []).where((e) => e['code'] == 'allergene');
    final restes = List<Json>.from(week['restes'] ?? const []);
    void choisir(int j) => setState(() => choisi = j.clamp(1, 7));
    Widget marge(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: w);

    // le glissé vaut sur toute la page, pas seulement sur la carte (courte un jour vide) ; le toucher du bandeau reste l'alternative (WCAG 2.5.7)
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() > 200) choisir(jour + (v < 0 ? 1 : -1));
      },
      child: RefreshIndicator(
        onRefresh: s.refresh,
        // 8 dp de marge au lieu de 16 pour le bandeau seul : ses 7 cases gardent 48 dp sur un écran de 360 dp
        child: ListView(
          padding: sousLaBarre(context, const EdgeInsets.fromLTRB(8, 8, 8, 16)),
          children: [
            for (final e in allergies) marge(Padding(padding: const EdgeInsets.only(bottom: 8), child: Alerte(e['texte'] as String, icone: LucideIcons.triangleAlert))),
            // avant le jour 1, aujourd'hui appartient au plan d'avant : il n'est pas dans le bandeau
            marge(CarteSession(week)),
            if (aujourdhui == 0) marge(const Aujourdhui()),
            if (week['foyer_change'] == true) marge(_BanniereFoyerChange(week)),
            // le soir des courses passé, sans dépense notée
            marge(const DepenseAttendue()),
            const SizedBox(height: 8),
            BandeauJours(debut: debutPlan(week), choisi: jour, aujourdhui: aujourdhui, avecRepas: avecRepas, onChoisir: choisir),
            const SizedBox(height: 8),
            marge(
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                child: JourValide(key: ValueKey(jour), week: week, jour: jour, date: dateDuJour(week, jour), aujourdhui: aujourdhui),
              ),
            ),
            const SizedBox(height: 8),
            // le plan d'abord ; les restes servent avant les prochaines courses
            if (restes.isNotEmpty) marge(_Restes(restes)),
            marge(
              Align(
                alignment: Alignment.centerLeft,
                child: Semantics(identifier: 'modifier-selection', child: TextButton.icon(icon: const Icon(LucideIcons.pencil), label: Text(context.t.semModifierSelection), onPressed: widget.onModifier)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Ce que bc.ts a signalé en trop (alertes [reste]) : à voir avant de refaire des courses, pour ne pas les racheter.
// Repliée par défaut (une ligne) : le détail par reste prenait jusqu'à ~300 dp sur une semaine à 4 restes, avant le planning du jour.
class _Restes extends StatelessWidget {
  const _Restes(this.restes);

  final List<Json> restes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ExpansionTile(
          leading: const PictoImage(Picto.repas),
          shape: const Border(),
          title: Text(context.t.semRestes(restes.length)),
          children: [
            for (final r in restes)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${r['nom']} · ${r['quantite']}'),
                    if ((r['conseil'] as String?)?.isNotEmpty == true) Text(r['conseil'], style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// Le foyer a changé depuis la dernière validation : la liste et le déroulé en cours ne reflètent plus les profils actuels.
class _BanniereFoyerChange extends StatelessWidget {
  const _BanniereFoyerChange(this.week);

  final Json week;

  Future<void> _recalculer(BuildContext context) async {
    final s = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final t = context.t;
    if (!await confirmerRecalcul(context, week['menu']) || !context.mounted) return;
    await run(context, () async {
      final inchange = await s.valider(week['semaine'] as String);
      messenger.showSnackBar(snack(inchange ? t.semRienChange : t.semDerouleRecalcule));
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        color: scheme.tertiaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(LucideIcons.info, color: scheme.onTertiaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(context.t.semFoyerChange, style: TextStyle(color: scheme.onTertiaryContainer)),
              ),
              TextButton(onPressed: () => _recalculer(context), child: Text(context.t.semRecalculer)),
            ],
          ),
        ),
      ),
    );
  }
}
