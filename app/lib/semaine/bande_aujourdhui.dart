import 'dart:math';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/bande.dart';
import '../core/cocotte.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'bandes.dart';
import 'jour_page.dart';
import 'repas_du_jour.dart';

// Avant le jour 1 du plan affiché, ou pendant qu'on choisit la semaine : ce qu'on mange aujourd'hui, pris dans le plan qui le contient.
class AujourdhuiAilleurs extends StatelessWidget {
  const AujourdhuiAilleurs({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // sur la semaine suivante, aujourd'hui appartient à l'active : on ne le répète pas
    if (s.affichee != s.semaine) return const SizedBox();
    if (s.planDu(s.maintenant) case (final Json plan, final int jour) when plan['menu'] != null) {
      final now = s.maintenant;
      // l'après-midi, demain midi n'a pas de bande à lui sur cet écran
      final demain = now.hour >= 15 ? s.repas(DateTime(now.year, now.month, now.day + 1), 'midi') : const <Service>[];
      final r = RepasDuJour(s, plan, jour);
      if (!r.vide || r.aSortir.isNotEmpty || demain.isNotEmpty) return BandeAujourdhui(r, demain: demain);
    }
    return const SizedBox();
  }
}

// La semaine en cours n'a pas de menu et l'app prépare la suivante : on peut encore composer les jours qui restent.
class ComposerEnCours extends StatelessWidget {
  const ComposerEnCours({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final w = s.aComposer;
    if (w == null) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: LienSouligne(context.t.semComposerEnCours, id: 'composer-semaine', onTap: () => s.composer(w['semaine'] as String)),
    );
  }
}

// Le prochain repas d'aujourd'hui en grand : le midi jusqu'à 15 h, puis le soir. Le reste de la journée se lit dessous.
class BandeAujourdhui extends StatelessWidget {
  const BandeAujourdhui(this.r, {super.key, this.demain = const []});

  final RepasDuJour r;
  final List<Service> demain;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final midi = r.a('midi'), soir = r.a('soir');
    final avantMidi = r.s.maintenant.hour < 15 && (midi.isNotEmpty || r.sansRepas('midi').isNotEmpty);
    final repas = avantMidi ? midi : soir;
    final moment = avantMidi ? t.semCeMidi : t.semCeSoir;
    final plusieurs = repas.length > 1;
    final titre = repas.isEmpty ? t.semCeMomentRien(moment) : t.semCeMoment(moment, plusieurs ? t.semPlusieursPlats(repas.length) : minuscule(repas.first.plat));
    final style = theme.textTheme.titleSmall?.copyWith(height: 1.2);
    final details = [
      for (final srv in repas)
        Text(
          plusieurs ? [majuscule(nomCourt(srv.plat)), ...srv.mangeurs.map((id) => r.s.membre(id)?['nom'] ?? id)].join(', ') : portionsDe(srv.parts),
          style: style,
        ),
      if (repas.any(r.cuisineeCeJour)) Text(t.semACuisinerCeSoir, style: style),
    ];
    // en entier et sur toute la largeur : c'est elle qu'on suit, pas un aperçu
    final consigne = plusieurs || repas.isEmpty || repas.any(r.cuisineeCeJour) ? null : r.consigne(repas.first);
    final suite = [
      if (avantMidi && soir.isNotEmpty) LigneIcone(LucideIcons.moon, t.semCeMoment(t.semCeSoir, soir.map((srv) => nomCourt(srv.plat)).toSet().join(', '))),
      for (final m in [if (avantMidi) 'midi', 'soir'])
        if (r.sansRepas(m) case final qui when qui.isNotEmpty) LigneIcone(LucideIcons.circleAlert, majuscule(t.semMomentRienPour(momentTexte(m), qui.join(', ')))),
      if (demain.isNotEmpty) LigneIcone(LucideIcons.sun, t.semCeMoment(t.semDemainMidi, demain.map((srv) => nomCourt(srv.plat)).toSet().join(', '))),
      if (r.aSortir.isNotEmpty) LigneIcone(LucideIcons.snowflake, r.texteASortir),
    ];
    final ids = {for (final srv in repas) srv.id}.toList();
    return Semantics(
      key: ValueKey('jour-${r.id}'),
      identifier: 'jour-${r.id}',
      button: true,
      label: demain.isEmpty ? r.lecture : '${r.lecture}. ${t.semCeMoment(t.semDemainMidi, demain.map((srv) => srv.plat).toSet().join(', '))}',
      excludeSemantics: true,
      onTap: () => ouvrirJour(context, r),
      child: Material(
        color: r.teinte.de(context),
        child: InkWell(
          onTap: () => ouvrirJour(context, r),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, c) => texteAgrandi(context) || ids.isEmpty ? _empile(context, titre, details, ids, c.maxWidth) : _cote(context, titre, details, ids, c.maxWidth),
              ),
              if (consigne != null) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 14), child: Text(consigne, style: theme.textTheme.bodyLarge)),
              if (suite.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), child: Column(children: suite)),
            ],
          ),
        ),
      ),
    );
  }

  // la cocotte déborde à droite, le titre à gauche en touche l'anse
  Widget _cote(BuildContext context, String titre, List<Widget> details, List<String> ids, double largeur) {
    const pot = 276.0, deborde = 58.0;
    final place = largeur - 20 - (pot - deborde) + 18;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 224),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(right: -deborde, top: 0, bottom: 0, child: Center(child: CocotteRecette(ids.first, largeur: pot))),
          // le deuxième plat du même repas, posé devant
          if (ids.length > 1) Positioned(right: 4, bottom: 4, child: CocotteRecette(ids[1], largeur: 120, angle: 22)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 0, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: place, child: Text(titre, textScaler: echelleTitre(context), style: styleAjuste(context, titre, Theme.of(context).textTheme.displaySmall!, place))),
                const SizedBox(height: 12),
                SizedBox(width: place - 12, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: details)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _empile(BuildContext context, String titre, List<Widget> details, List<String> ids, double largeur) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Text(titre, textScaler: echelleTitre(context), style: styleAjuste(context, titre, Theme.of(context).textTheme.displaySmall!, largeur - 40)),
        if (ids.isNotEmpty)
          Center(
            child: Wrap(children: [for (final id in ids.take(2)) CocotteRecette(id, largeur: min(ids.length > 1 ? 150 : 270, largeur - 40))]),
          ),
        ...details,
      ],
    ),
  );
}
