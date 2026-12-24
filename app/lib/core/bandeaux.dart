import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'bande.dart';
import 'mots.dart';
import 'weeks.dart';

// Au-dessus de l'onglet affiché, sur toute la largeur : ce qui touche toute l'app, réseau absent ou nouvelle version.
class _Bandeau extends StatelessWidget {
  const _Bandeau({required this.titre, required this.lignes, required this.icone, this.actions = const []});

  final String titre;
  final List<String> lignes;
  final IconData icone;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Bande(
        couleur: theme.colorScheme.surfaceContainerLowest,
        marge: EdgeInsets.fromLTRB(20, 12, 20, actions.isEmpty ? 12 : 6),
        child: Row(
          spacing: 14,
          children: [
            ExcludeSemantics(child: Icon(icone, size: 28)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titre, style: theme.textTheme.titleMedium),
                  for (final l in lignes) Text(l, style: theme.textTheme.bodyMedium),
                  if (actions.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: actions)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Sans réseau, l'app montre la dernière copie, et dit de quand elle date.
class BandeauHorsLigne extends StatelessWidget {
  const BandeauHorsLigne(this.le, {super.key});

  final DateTime le;

  @override
  Widget build(BuildContext context) => _Bandeau(
    icone: LucideIcons.cloudOff,
    titre: context.t.horsLigneTitre,
    lignes: [context.t.horsLigneDonnees(jours[le.weekday - 1], heureComplete(le))],
  );
}

// Le même dans Courses, posé sur le bas de la liste : court, il ne doit pas la cacher ; en grand texte, le titre et l'action seulement.
class BandeauCoursesHorsLigne extends StatelessWidget {
  const BandeauCoursesHorsLigne({super.key, required this.onReessayer});

  final VoidCallback onReessayer;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final grand = MediaQuery.textScalerOf(context).scale(10) > 13;
    return _Bandeau(
      icone: LucideIcons.cloudOff,
      titre: grand ? t.horsLigneTitre : t.horsLigneTitreCourses,
      lignes: [if (!grand) t.horsLigneCourses],
      actions: [LienSouligne(t.semReessayer, id: 'courses-reessayer', onTap: onReessayer)],
    );
  }
}

class BandeauMaj extends StatelessWidget {
  const BandeauMaj({super.key, required this.onPlusTard, required this.onInstaller});

  final VoidCallback onPlusTard, onInstaller;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return _Bandeau(
      icone: LucideIcons.download,
      titre: t.majTitre,
      lignes: [t.majTexte],
      actions: [
        Semantics(identifier: 'maj-installer', child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(64, 48)), onPressed: onInstaller, child: Text(t.mettreAJour))),
        Semantics(identifier: 'maj-plus-tard', child: TextButton(onPressed: onPlusTard, child: Text(t.plusTard))),
      ],
    );
  }
}
