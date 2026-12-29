import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/bande.dart';
import '../core/cocotte.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'allergies.dart';
import 'bande_recette.dart';
import 'filtres.dart';
import 'recette_memo.dart';

// Le haut de la fiche : la cocotte posée à cheval sur le fond de la recette, le nom, l'essentiel, ce que chaque allergique doit savoir.
class EnteteRecette extends StatelessWidget {
  const EnteteRecette(this.r, {super.key, required this.id, required this.alertes});

  final Json r;
  final String id;
  // le détail de chaque alerte vit sous l'onglet Nutrition : ici, un mot qui y amène
  final int alertes;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final t = context.t;
    final jours = r['frigo_jours'] as int;
    final description = r['description'] as String? ?? '';
    final aime = quiAime(r);
    final fait = theme.textTheme.titleSmall?.copyWith(fontSize: 16, fontWeight: FontWeight.w600);
    final ecran = MediaQuery.sizeOf(context);
    // les onglets doivent rester visibles sans défiler sur un petit écran (360 × 640)
    final pot = math.min(math.min(ecran.width * .9, 420.0), ecran.height * .37 * 270 / 220);
    final allergies = allergiesDuFoyer(s, r);
    final concernes = [for (final a in allergies) if (a.presents.isNotEmpty) a];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          alignment: Alignment.topCenter,
          children: [
            Positioned(top: 0, left: 0, right: 0, bottom: 30, child: ColoredBox(color: couleursDe(id).fond.de(context))),
            CocotteRecette(id, largeur: pot),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Semantics(container: true, header: true, child: Text(r['nom'] as String, textScaler: echelleTitre(context), style: theme.textTheme.displaySmall?.copyWith(fontSize: 34))),
              if (description.isNotEmpty) Text(description, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyLarge),
              Text('${t.recMetaBande(duree(dureeRecette(r)), euros(r['cout_portion'] as num))}, ${jours == 0 ? t.recJourMeme : t.recJoursAuFrigo(jours)}', style: theme.textTheme.titleMedium),
              // la photo est générée : elle ne prouve rien sur le plat, encore moins sur ses allergènes
              if (r['photo'] == true) Text(t.recImageIllustration, style: theme.textTheme.bodyMedium),
              for (final a in allergies)
                if (a.presents.isEmpty) Text(constatAllergie(a), style: fait),
              for (final x in aEviter(r)) Text(x, style: fait),
              if (aime != null) Text(aime, style: fait),
            ],
          ),
        ),
        if (concernes.isNotEmpty) _Contient(concernes),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (alertes > 0) LienSouligne(t.recAlertesNutrition(alertes), onTap: () => DefaultTabController.of(context).animateTo(2)),
              // le mémo (« moins de sel, doubler l'ail ») parle de préparation : visible sous tout onglet, replié sur une ligne
              EncartMemo(recetteId: id, nom: r['nom'] as String, memo: r['memo'] as String? ?? ''),
            ],
          ),
        ),
      ],
    );
  }
}

// Le plat contient ce que quelqu'un du foyer ne peut pas manger : on le dit en grand, sans empêcher de l'ajouter ; la validation tranchera.
class _Contient extends StatelessWidget {
  const _Contient(this.concernes);

  final List<Allergie> concernes;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final (fond, texte) = BandeEncre.couleurs(context);
    final codes = {for (final a in concernes) ...a.presents}.toList();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Bande(
        couleur: fond,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.t.recContient(nommer(s, codes)), style: theme.textTheme.titleMedium?.copyWith(fontSize: 18, height: 23 / 18, fontWeight: FontWeight.w800, color: texte)),
            Text(context.t.recContientQui(enumerer([for (final a in concernes) a.nom]), concernes.length), style: theme.textTheme.bodyLarge?.copyWith(color: texte)),
          ],
        ),
      ),
    );
  }
}
