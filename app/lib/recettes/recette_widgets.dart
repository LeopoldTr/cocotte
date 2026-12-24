import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/weeks.dart';
import '../core/icones.dart';
import '../core/mots.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../cuisine/gestes.dart';
import '../l10n/l10n.dart';
import 'doses.dart';

// Un fait sur la recette (régime, conservation, allergène) : pas une action, donc pas une puce Material.
class Etiquette extends StatelessWidget {
  const Etiquette(this.texte, {super.key, this.icone, this.lu, this.petite = false});

  final String texte;
  final Picto? icone;
  // ce que lit TalkBack quand le texte seul ne suffit pas (« frigo 3 j »)
  final String? lu;
  // sous le nom d'une carte d'idée, sans lui faire concurrence
  final bool petite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: scheme.surfaceContainerHigh,
        shape: const RoundedRectangleBorder(borderRadius: Arrondi.petit),
      ),
      child: Padding(
        padding: petite ? const EdgeInsets.symmetric(horizontal: 8, vertical: 2) : const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icone != null) ...[PictoImage(icone!, taille: petite ? 14 : 16), SizedBox(width: petite ? 4 : 6)],
            Flexible(
              child: Text(texte, semanticsLabel: lu, style: (petite ? theme.textTheme.labelMedium : theme.textTheme.labelLarge)?.copyWith(color: scheme.onSurface)),
            ),
          ],
        ),
      ),
    );
  }
}

// Collée en bas de la fiche : les parts règlent les doses affichées ; dans la semaine à préparer, elles règlent aussi la sélection.
class BarreParts extends StatelessWidget {
  const BarreParts({super.key, required this.nom, required this.p, required this.pas, required this.choisie, this.prevue = false, required this.onChanged, this.onAjouter, this.onRetirer});

  final String nom;
  final int p;
  final int pas;
  // déjà dans la semaine : − et + changent la sélection, on ne propose plus que de la retirer
  final bool choisie;
  // ouverte depuis un repas : ce sont les parts prévues au menu
  final bool prevue;
  final ValueChanged<int> onChanged;
  final VoidCallback? onAjouter, onRetirer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.t;
    final encre = theme.colorScheme.onSurface;
    final parts = t.recNParts(p);
    // les mots de la barre grandissent comme les titres : elle ne mange pas la fiche en grand texte
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Material(
      color: theme.colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 16, 8),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: onAjouter == null ? WrapAlignment.center : WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      identifier: 'portions-moins',
                      child: IconButton(tooltip: choisie ? t.recRetirerPortions(nom) : t.recMoinsPortions, color: encre, icon: const Icon(LucideIcons.minus), onPressed: p > pas ? () => onChanged(p - pas) : null),
                    ),
                    Semantics(
                      identifier: 'portions',
                      label: choisie ? t.recDansMaSemaine(portionsDe(p)) : [t.recAfficherPour(portionsDe(p)), if (prevue) t.recPortionsPrevues].join('. '),
                      liveRegion: true,
                      excludeSemantics: true,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(parts, textScaler: echelleTitre(context), style: theme.textTheme.titleLarge),
                          if (choisie || prevue) Text(choisie ? t.recDansTaSemaine : t.recPortionsPrevues, textScaler: echelleTitre(context), style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600, height: 1.1)),
                        ],
                      ),
                    ),
                    Semantics(
                      identifier: 'portions-plus',
                      child: IconButton(tooltip: choisie ? t.recAjouterPortions(nom) : t.recPlusPortions, color: encre, icon: const Icon(LucideIcons.plus), onPressed: p + pas <= 40 ? () => onChanged(p + pas) : null),
                    ),
                  ],
                ),
                if (choisie)
                  Semantics(identifier: 'selection-retirer', child: OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size(64, 56)), onPressed: onRetirer, child: Text(t.retirer, semanticsLabel: t.recRetirerRecette(nom))))
                else if (onAjouter != null)
                  Semantics(identifier: 'selection-ajouter', child: FilledButton(style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10)), onPressed: onAjouter, child: Text(t.ajouter))),
              ],
            ),
          ),
        ),
      ),
    ),
    );
  }
}

// Une étape : un grand chiffre, le geste avec ses doses en gras, les minutes.
class EtapeVue extends StatelessWidget {
  const EtapeVue(this.numero, this.e, {super.key, required this.facteur});

  final int numero;
  final Json e;
  final num facteur;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titre = echelleTitre(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 36),
              child: Text('$numero', textScaler: titre, style: theme.textTheme.displaySmall?.copyWith(height: 32 / 35)),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text.rich(
                TextSpan(children: spansEtape(e, facteur, const TextStyle(fontWeight: FontWeight.w800))),
                style: theme.textTheme.bodyLarge?.copyWith(fontSize: 17, height: 1.3),
              ),
            ),
            const SizedBox(width: 12),
            Text(context.t.recMinutesInsecable(e['min'] as num), textScaler: titre, style: theme.textTheme.titleLarge?.copyWith(fontSize: 19, height: 1.2)),
          ],
        ),
      ),
    );
  }
}

// Un ingrédient à sa quantité pour les portions affichées : la fiche recette et la mise en place en cuisine
class LigneIngredient extends StatelessWidget {
  const LigneIngredient(this.l, {super.key, required this.facteur, this.note});

  final Json l;
  final num facteur;
  // en cuisine : ce qu'il faut laisser aux autres recettes quand l'article est partagé
  final String? note;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final nom = l['nom'] as String;
    final article = s.articles[nom];
    final piece = l['unite'] == 'piece' ? (article?['poids_piece'] as num?) : null;
    final dose = quantite(l, facteur: facteur, gParCs: article?['g_par_cs']);
    // ce qui, dans cet ingrédient, est interdit à quelqu'un du foyer
    final evites = {for (final m in s.membres) ...List<String>.from(m['profil']?['allergenes'] ?? const [])};
    final presents = [for (final a in List<String>.from(article?['allergenes'] ?? const [])) if (evites.contains(a)) a];
    final grand = MediaQuery.textScalerOf(context).scale(10) > 13;
    final quantiteVue = Text(dose, textScaler: echelleTitre(context), style: theme.textTheme.titleLarge?.copyWith(fontSize: 22));
    final nomVu = Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(nom, style: theme.textTheme.bodyLarge?.copyWith(fontSize: 17, fontWeight: presents.isEmpty ? FontWeight.w500 : FontWeight.w800)),
        if (piece != null) Text(context.t.recPoidsPiece(nombreCourt(piece)), style: theme.textTheme.bodyMedium),
        if (presents.isNotEmpty) Mention(presents.map(s.referentiel.allergene).join(', ')),
        if (note != null) Text(note!, style: theme.textTheme.bodyMedium),
      ],
    );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              FoodIcon(nom, size: 48),
              const SizedBox(width: 14),
              if (grand)
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [quantiteVue, nomVu]))
              else ...[
                ConstrainedBox(constraints: const BoxConstraints(minWidth: 92, maxWidth: 130), child: quantiteVue),
                const SizedBox(width: 12),
                Expanded(child: nomVu),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
