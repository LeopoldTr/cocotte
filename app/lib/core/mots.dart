import 'package:material_ui/material_ui.dart';

// Un choix à faire : sa valeur, le mot affiché, son identifiant Maestro et ce que lit TalkBack quand le mot est abrégé.
typedef Mot<T> = ({T valeur, String texte, String? id, String? lu});

// « Choisir un mot » : à la place des puces, segments et boutons radio, des mots posés sur la bande ; le retenu passe en lettres rondes, souligné d'un trait épais.
class ChoixMots<T> extends StatelessWidget {
  const ChoixMots(this.mots, {super.key, required this.choisis, required this.onChoisir, this.plusieurs = false, this.actif});

  final List<Mot<T>> mots;
  final Set<T> choisis;
  // sans action, le choix se lit seulement
  final ValueChanged<T>? onChoisir;
  // plusieurs mots à la fois : TalkBack annonce des cases à cocher plutôt que des boutons radio
  final bool plusieurs;
  final bool Function(T)? actif;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 16,
    children: [
      for (final m in mots)
        _Mot(m.texte, key: m.id == null ? null : ValueKey(m.id!), id: m.id, lu: m.lu, choisi: choisis.contains(m.valeur), plusieurs: plusieurs, onTap: onChoisir == null || actif?.call(m.valeur) == false ? null : () => onChoisir!(m.valeur)),
    ],
  );
}

class _Mot extends StatelessWidget {
  const _Mot(this.texte, {super.key, required this.id, required this.lu, required this.choisi, required this.plusieurs, required this.onTap});

  final String texte;
  final String? id, lu;
  final bool choisi, plusieurs;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final encre = theme.colorScheme.onSurface;
    final retenu = theme.textTheme.titleLarge?.copyWith(fontSize: 23, height: 1.1, color: encre);
    final simple = theme.textTheme.bodyLarge?.copyWith(fontSize: 19, height: 1.15, fontWeight: FontWeight.w600, color: encre);
    return Semantics(
      identifier: id,
      label: lu ?? texte,
      button: true,
      enabled: onTap != null,
      inMutuallyExclusiveGroup: !plusieurs,
      checked: choisi,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Align(
            alignment: Alignment.bottomLeft,
            widthFactor: 1,
            heightFactor: 1,
            child: Container(
              padding: const EdgeInsets.only(top: 9, bottom: 5),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: choisi ? encre : Colors.transparent, width: 5))),
              // le mot retenu réserve toujours sa place : choisir ne déplace pas les voisins
              child: Stack(
                alignment: AlignmentDirectional.centerStart,
                children: [
                  if (choisi)
                    Text(texte, style: retenu)
                  else ...[
                    Visibility.maintain(visible: false, child: RichText(text: TextSpan(text: texte, style: retenu), textScaler: MediaQuery.textScalerOf(context))),
                    Text(texte, style: simple),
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

// Une action secondaire posée sur une bande : un mot rond souligné, sans bouton autour.
class LienSouligne extends StatelessWidget {
  const LienSouligne(this.texte, {super.key, this.id, required this.onTap});

  final String texte;
  final String? id;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      identifier: id,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              texte,
              style: theme.textTheme.titleLarge?.copyWith(fontSize: 19, height: 1.3, color: theme.colorScheme.onSurface, decoration: TextDecoration.underline, decorationColor: theme.colorScheme.onSurface, decorationThickness: 2),
            ),
          ),
        ),
      ),
    );
  }
}

// Un mot à l'encre pleine, sans arrondi : ce qu'il ne faut pas manquer (« arachides, pas pour Lina »).
class Mention extends StatelessWidget {
  const Mention(this.texte, {super.key});

  final String texte;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.onSurface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(7, 1, 7, 2),
        child: Text(texte, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.surface)),
      ),
    );
  }
}
