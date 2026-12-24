import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/icones.dart';
import '../core/pictos.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';
import 'gestes.dart';

// Au-dessus de l'étape, fixe : on passe d'une étape à l'autre, on voit si elle est faite et par qui.
class EnteteEtape extends StatelessWidget {
  const EnteteEtape({super.key, required this.numero, required this.total, required this.minutes, required this.fait, this.par, this.onPrecedente, this.onSuivante});

  final int numero;
  final int total;
  final num minutes;
  final bool fait;
  // l'autre cuisinier, s'il l'a faite
  final String? par;
  final VoidCallback? onPrecedente;
  final VoidCallback? onSuivante;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Semantics(identifier: 'etape-precedente', child: IconButton(icon: const Icon(LucideIcons.chevronLeft), tooltip: context.t.cuiEtapePrecedente, onPressed: onPrecedente)),
        // à 200 % de texte, la puce passe à la ligne au lieu de pousser les flèches hors de l'écran
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(context.t.cuiEtapeSur(numero, total, minutes), textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
              if (fait) PuceFaite(par: par),
            ],
          ),
        ),
        Semantics(identifier: 'etape-suivante', child: IconButton(icon: const Icon(LucideIcons.chevronRight), tooltip: context.t.cuiEtapeSuivante, onPressed: onSuivante)),
      ],
    );
  }
}

// « Faite » ou « Faite par Camille » : une puce lavande avec sa coche, pas seulement une couleur
class PuceFaite extends StatelessWidget {
  const PuceFaite({super.key, this.par});

  final String? par;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(color: scheme.tertiaryContainer, shape: const StadiumBorder()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.check, size: 16, color: scheme.onTertiaryContainer),
            const SizedBox(width: 4),
            Flexible(
              child: Text(par == null ? context.t.cuiFaite : context.t.cuiFaitePar(par!), style: Theme.of(context).textTheme.labelLarge?.copyWith(color: scheme.onTertiaryContainer)),
            ),
          ],
        ),
      ),
    );
  }
}

// Un geste : les quantités en gras surlignées, chaque ingrédient précédé de son icône à sa première mention (marquée par le serveur).
List<InlineSpan> spansGeste(BuildContext context, List<Json> geste, num facteur) {
  final scheme = Theme.of(context).colorScheme;
  final gras = TextStyle(fontWeight: FontWeight.w800, backgroundColor: scheme.tertiaryContainer.withValues(alpha: .4));
  return [
    for (final s in geste) ...[
      if (s['ingredient'] case final String cle)
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: DecoratedBox(
              decoration: ShapeDecoration(color: scheme.surfaceContainerHigh, shape: const CircleBorder()),
              child: Padding(padding: const EdgeInsets.all(3), child: FoodIcon(cle, size: 22)),
            ),
          ),
        ),
      ...avecQuantites([s], facteur, gras),
    ],
  ];
}

// Le texte de l'étape affichée, à même le fond : gros pour être lu à 50 cm, un trait entre les gestes.
class EtapeCuisine extends StatelessWidget {
  const EtapeCuisine({super.key, required this.step, required this.facteur, required this.onMinuteur});

  final Json step;
  final num facteur;
  // les minuteurs du milieu de l'étape ; celui qui la termine est le bouton du bas. Null : un minuteur de l'étape tourne déjà
  final void Function(int min)? onMinuteur;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final texte = styleEtape(theme.textTheme);
    final fin = minuteurFinal(step);
    final minuteurs = onMinuteur == null ? const <int>[] : minuteursDe(step).where((m) => m != fin).toList();
    final morceaux = gestesDe(step);
    // jusqu'à 150 % : au-delà, une étape ne tient plus à l'écran
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // minuteurs avant le texte : une longue étape défile, eux restent sous le pouce
          if (minuteurs.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final m in minuteurs)
                    Semantics(
                      key: ValueKey('minuteur-$m'),
                      identifier: 'minuteur-$m',
                      child: ActionChip(
                        avatar: const PictoImage(Picto.minuteur, taille: 16),
                        label: Text(context.t.cuiMinuteurMin(m), style: TextStyle(color: theme.colorScheme.onTertiaryContainer)),
                        backgroundColor: theme.colorScheme.tertiaryContainer,
                        onPressed: () => onMinuteur!(m),
                      ),
                    ),
                ],
              ),
            ),
          for (final (i, g) in morceaux.indexed) ...[
            if (i > 0) Divider(height: 24, color: theme.colorScheme.outlineVariant),
            // un nœud TalkBack par geste, comme une ligne de liste ; lu d'une traite, l'icône d'un ingrédient ne coupe pas la phrase
            Semantics(
              container: true,
              label: avecQuantites(g, facteur, const TextStyle()).map((t) => t.text).join(),
              excludeSemantics: true,
              child: Text.rich(TextSpan(style: texte, children: spansGeste(context, g, facteur))),
            ),
          ],
        ],
      ),
    );
  }
}

// La barre du bas, toujours sous le pouce, sur son propre fond. À 200 % de texte elle grandit (hauteur minimale, pas fixe).
// - étape à faire : « Fait, suivante » ; finie par une cuisson : « Lancer 40 min », avec « Déjà fait » à côté
// - étape au four : « Pendant ce temps : Gratin » ; elle sera faite quand son minuteur sonnera
// - étape faite : l'étape suivante à faire, et « Annuler » pour la décocher
// - recette finie : la recette suivante
Widget barreEtape(
  BuildContext context, {
  required bool fait,
  required bool envoi,
  required VoidCallback onTerminer,
  required VoidCallback onDefaire,
  int? minuteur,
  VoidCallback? onLancer,
  bool enCuisson = false,
  String? autre,
  VoidCallback? onAutre,
  VoidCallback? onEtapeSuivante,
  String? suivante,
  VoidCallback? onSuivante,
}) {
  final scheme = Theme.of(context).colorScheme;
  const chargement = SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2));
  final haut = FilledButton.styleFrom(minimumSize: const Size(0, 56));
  final contour = OutlinedButton.styleFrom(minimumSize: const Size(0, 56), padding: const EdgeInsets.symmetric(horizontal: 12));
  Widget principal(String id, IconData icone, String texte, VoidCallback? onPressed) => Semantics(
    identifier: id,
    child: FilledButton.icon(style: haut, icon: envoi ? chargement : Icon(icone), label: Text(texte, textAlign: TextAlign.center), onPressed: envoi ? null : onPressed),
  );
  Widget secondaire(String id, IconData icone, String texte, VoidCallback onPressed) => Semantics(
    identifier: id,
    child: OutlinedButton.icon(style: contour, icon: Icon(icone), label: Text(texte, textAlign: TextAlign.center), onPressed: envoi ? null : onPressed),
  );
  Widget avecSecondaire(Widget gauche, Widget? bouton) => Row(
    children: [
      Expanded(flex: 2, child: gauche),
      if (bouton != null) ...[const SizedBox(width: 8), Expanded(flex: 3, child: bouton)],
    ],
  );
  final t = context.t;
  final cocher = secondaire('etape-cocher', LucideIcons.check, t.cuiDejaFait, onTerminer);
  final Widget contenu;
  if (suivante != null) {
    contenu = principal('recette-suivante', LucideIcons.arrowRight, t.cuiRecetteSuivante(suivante), onSuivante);
  } else if (fait) {
    final defaire = secondaire('etape-defaire', LucideIcons.undo2, t.annuler, onDefaire);
    contenu = avecSecondaire(defaire, onEtapeSuivante == null ? null : principal('etape-a-faire', LucideIcons.arrowRight, t.cuiEtapeSuivante, onEtapeSuivante));
  } else if (enCuisson) {
    contenu = avecSecondaire(cocher, principal('pendant-ce-temps', LucideIcons.arrowRight, autre == null ? t.cuiEnCuisson : t.cuiPendantCeTemps(autre), onAutre));
  } else if (minuteur != null) {
    contenu = avecSecondaire(cocher, principal('etape-lancer', LucideIcons.timer, t.cuiLancer(minuteur), onLancer));
  } else {
    contenu = principal('etape-terminee', LucideIcons.check, t.cuiFaitSuivante, onTerminer);
  }
  return DecoratedBox(
    decoration: BoxDecoration(color: scheme.surfaceContainer, border: Border(top: BorderSide(color: scheme.outlineVariant))),
    child: SafeArea(
      top: false,
      child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: contenu),
    ),
  );
}
