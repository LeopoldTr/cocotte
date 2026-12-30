import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons_600.dart';

import '../core/api.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';
import 'gestes.dart';

// « Faite » ou « Faite par Camille », au-dessus du texte de l'étape
class EtapeFaite extends StatelessWidget {
  const EtapeFaite({super.key, this.par});

  // l'autre cuisinier, s'il l'a faite
  final String? par;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: [
      const Icon(LucideIcons600.check, size: 24),
      Expanded(child: Text(par == null ? context.t.cuiFaite : context.t.cuiFaitePar(par!), textScaler: echelleTitre(context), style: Theme.of(context).textTheme.titleLarge)),
    ],
  );
}

// les minuteurs du milieu de l'étape ; celui qui la termine est le bouton du bas
List<int> minuteursAuMilieu(Json step) {
  final fin = minuteurFinal(step);
  return minuteursDe(step).where((m) => m != fin).toList();
}

// Le texte de l'étape affichée, à même le fond, en entier et les quantités à l'échelle : gros pour être lu à 50 cm.
class EtapeCuisine extends StatelessWidget {
  const EtapeCuisine({super.key, required this.step, required this.facteur, required this.onMinuteur, this.taille});

  final Json step;
  final num facteur;
  final double? taille;
  // Null : un minuteur de l'étape tourne déjà
  final void Function(int min)? onMinuteur;

  @override
  Widget build(BuildContext context) {
    final texte = styleEtape(Theme.of(context).textTheme).copyWith(fontSize: taille);
    final gras = TextStyle(fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.onSurface);
    final minuteurs = onMinuteur == null ? const <int>[] : minuteursAuMilieu(step);
    // jusqu'à 150 % : au-delà, une étape ne tient plus à l'écran
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          // un nœud TalkBack par geste, comme une ligne de liste
          for (final g in gestesDe(step)) Semantics(container: true, child: Text.rich(TextSpan(style: texte, children: _insecables(avecQuantites(g, facteur, gras))))),
          if (minuteurs.isNotEmpty)
            Wrap(
              spacing: 10,
              children: [
                for (final m in minuteurs)
                  Semantics(
                    key: ValueKey('minuteur-$m'),
                    identifier: 'minuteur-$m',
                    child: OutlinedButton.icon(icon: const Icon(LucideIcons.timer), label: Text(context.t.cuiMinuteurMin(m)), onPressed: () => onMinuteur!(m)),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

// « 600 ml » ne se coupe pas en bout de ligne
List<TextSpan> _insecables(List<TextSpan> spans) => [for (final s in spans) s.style == null ? s : TextSpan(text: s.text!.replaceAll(' ', '\u00a0'), style: s.style)];

// La barre du bas, toujours sous le pouce. À 200 % de texte elle grandit (hauteur minimale, pas fixe).
// - étape à faire : « Fait, suivante » ; finie par une cuisson : « Lancer 40 min », avec « Déjà fait » à côté
// - étape au four : « Pendant ce temps : Gratin » ; elle sera faite quand son minuteur sonnera
// - étape faite : l'étape suivante à faire, et « Rouvrir » pour la décocher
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
  const chargement = SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2));
  final haut = FilledButton.styleFrom(minimumSize: const Size(0, 56));
  final discret = TextButton.styleFrom(minimumSize: const Size(0, 56));
  Widget principal(String id, String texte, VoidCallback? onPressed) => Semantics(
    identifier: id,
    child: FilledButton(style: haut, onPressed: envoi ? null : onPressed, child: envoi ? chargement : Text(texte, textAlign: TextAlign.center)),
  );
  Widget secondaire(String id, String texte, VoidCallback onPressed) => Semantics(
    identifier: id,
    child: TextButton(style: discret, onPressed: envoi ? null : onPressed, child: Text(texte, textAlign: TextAlign.center)),
  );
  Widget avecSecondaire(Widget gauche, Widget? bouton) => Row(
    children: [
      Expanded(flex: 2, child: gauche),
      if (bouton != null) ...[const SizedBox(width: 8), Expanded(flex: 3, child: bouton)],
    ],
  );
  final t = context.t;
  final cocher = secondaire('etape-cocher', t.cuiDejaFait, onTerminer);
  final Widget contenu;
  if (suivante != null) {
    contenu = principal('recette-suivante', t.cuiRecetteSuivante(suivante), onSuivante);
  } else if (fait) {
    final defaire = secondaire('etape-defaire', t.cuiRouvrir, onDefaire);
    contenu = avecSecondaire(defaire, onEtapeSuivante == null ? null : principal('etape-a-faire', t.cuiEtapeSuivante, onEtapeSuivante));
  } else if (enCuisson) {
    contenu = avecSecondaire(cocher, principal('pendant-ce-temps', autre == null ? t.cuiEnCuisson : t.cuiPendantCeTemps(autre), onAutre));
  } else if (minuteur != null) {
    contenu = avecSecondaire(cocher, principal('etape-lancer', t.cuiLancer(minuteur), onLancer));
  } else {
    contenu = principal('etape-terminee', t.cuiFaitSuivante, onTerminer);
  }
  return SafeArea(
    top: false,
    child: Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 12), child: contenu),
  );
}
