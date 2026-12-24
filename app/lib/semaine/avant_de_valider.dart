import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/bande.dart';
import '../core/cocotte.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';

void ouvrirAvantDeValider(BuildContext context, Json week, VoidCallback onValider) {
  final s = AppScope.of(context);
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AppScope(state: s, child: AvantDeValider(week, onValider: onValider))));
}

// Avant de valider : la semaine en une phrase, les allergies, ce qui mérite un coup d'œil, puis ce que la validation déclenche.
class AvantDeValider extends StatelessWidget {
  const AvantDeValider(this.week, {super.key, required this.onValider});

  final Json week;
  final VoidCallback onValider;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final apercu = week['apercu'] as Json? ?? const {};
    final choisis = [for (final p in List<Json>.from(week['propositions'])) if ((p['portions'] as int) > 0) p];
    final portions = choisis.fold<int>(0, (n, p) => n + (p['portions'] as int));
    final controles = {for (final c in List<Json>.from(apercu['controles'] ?? const [])) c['cle'] as String: c};
    bool ok(String cle) => controles[cle]?['ok'] != false;
    final budget = week['budget'] as num;
    final minutes = (apercu['duree_batch'] ?? apercu['session_min']) as num?;
    final maxMin = s.reglages['session_max_min'] as num?;
    final couverts = apercu['couverts'] as Json?;
    final repas = couverts == null ? t.semPortionsSur('$portions', '${week['objectif']}') : t.semRepasSur('${couverts['servis']}', '${couverts['total']}');
    final cout = euros(apercu['cout'] as num? ?? 0);
    final facteur = (week['calibrage']?['facteur'] as num?) ?? 1;
    // les allergies ont leur bande ; tout le reste qui cloche se lit ensemble
    final aSavoir = [for (final c in controles.values) if (c['ok'] == false && c['cle'] != 'allergenes') c];
    final enOrdre = [for (final c in controles.values) if (c['ok'] == true && !const {'repas', 'budget', 'duree'}.contains(c['cle'])) c];
    final allergies = List<Json>.from(apercu['allergies'] ?? const []);
    final etiquettes = apercu['etiquettes'] as int? ?? 0;
    final (fondEncre, surEncre) = BandeEncre.couleurs(context);
    final corps = theme.textTheme.bodyLarge;
    Widget ligne(IconData icone, String texte) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Icon(icone, size: 22),
          Expanded(child: Text(texte, style: corps)),
        ],
      ),
    );
    String phrase(Json c) => t.semControle(c['titre'] as String, c['detail'] as String? ?? '');

    return Scaffold(
      appBar: AppBar(),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Semantics(
                    header: true,
                    child: Text(switch (s.jourDeSession(week)) { final jour? => t.semPlatsAuFeu(majuscule(jour), '${choisis.length}'), _ => t.semPlatsAuFeuSansJour('${choisis.length}') }, textScaler: echelleTitre(context), style: theme.textTheme.displayMedium),
                  ),
                ),
                _Rangee([for (final p in choisis) p['recette']['id'] as String]),
                Bande(
                  couleur: Teinte.pois.de(context),
                  marge: const EdgeInsets.fromLTRB(20, 16, 20, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(minutes == null ? t.semBilanCourt(repas, cout) : t.semBilan(repas, cout, duree(minutes)), textScaler: echelleTitre(context), style: theme.textTheme.headlineLarge),
                      if (ok('budget') && ok('duree') && maxMin != null) Text(t.semSousLimites(eurosRond(budget.round()), duree(maxMin)), style: corps),
                      if (facteur != 1) Text(t.semCoutAjuste(decimal(facteur, 2)), style: corps),
                    ],
                  ),
                ),
                if (allergies.isNotEmpty)
                  Bande(
                    couleur: fondEncre,
                    marge: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final a in allergies) ...[
                          Text(a['titre'] as String, style: theme.textTheme.titleMedium?.copyWith(color: surEncre)),
                          Text(a['detail'] as String, style: corps?.copyWith(color: surEncre)),
                        ],
                        if (etiquettes > 0) Text(t.semEtiquettesALire(etiquettes), style: corps?.copyWith(color: surEncre)),
                        const SizedBox(height: 4),
                        Text(t.semControleLimite, style: theme.textTheme.bodyMedium?.copyWith(color: surEncre)),
                      ],
                    ),
                  ),
                if (aSavoir.isNotEmpty)
                  Bande(
                    couleur: Teinte.lavande.de(context),
                    marge: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(t.semASavoir('${aSavoir.length}'), style: theme.textTheme.titleLarge),
                        for (final c in aSavoir) Text(phrase(c), style: corps),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(header: true, child: Text(t.semCeQuiVaSePasser, style: theme.textTheme.titleLarge)),
                      const SizedBox(height: 4),
                      ligne(LucideIcons.shoppingBasket, t.semListeCoursesTout),
                      ligne(LucideIcons.cookingPot, t.semDerouleTout),
                      ligne(LucideIcons.snowflake, t.semRappelsDecongelation),
                      const SizedBox(height: 14),
                      Semantics(header: true, child: Text(t.semEtAussi, style: theme.textTheme.titleLarge)),
                      const SizedBox(height: 4),
                      for (final c in enOrdre) if (c['cle'] != 'allergenes' || allergies.isEmpty) ligne(LucideIcons.check, phrase(c)),
                      if (apercu['co2_portion'] case final num co2) ligne(LucideIcons.leaf, t.semCo2Portion(decimal(co2, 1))),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Semantics(
                identifier: 'valider-semaine',
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      Navigator.pop(context);
                      onValider();
                    },
                    child: Text(t.semValiderSemaine),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Les cocottes de la semaine, qui se chevauchent d'un bord à l'autre, une haute, une basse
class _Rangee extends StatelessWidget {
  const _Rangee(this.ids);

  final List<String> ids;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final n = ids.length.clamp(1, 7);
      final pot = switch (n) { 1 => 210.0, 2 => 190.0, 3 => 164.0, _ => 146.0 };
      // de -18 à +18 px hors de l'écran ; peu de plats se groupent au milieu
      final pas = n == 1 ? 0.0 : ((c.maxWidth + 36 - pot) / (n - 1)).clamp(0.0, pot * .86);
      final gauche = (c.maxWidth - pot - pas * (n - 1)) / 2;
      return ClipRect(
        child: SizedBox(
          height: Cocotte.hauteur(pot) + 62,
          child: Stack(
            children: [
              for (final (i, id) in ids.take(n).indexed)
                Positioned(left: gauche + i * pas, top: 14 + (i.isEven ? 0 : 30), child: CocotteRecette(id, largeur: pot, angle: i.isEven ? -18 : 22)),
            ],
          ),
        ),
      );
    },
  );
}
