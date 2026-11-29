import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'pays.dart';
import 'profil_champs.dart';

// les pictogrammes des clés du référentiel (GET /reference) ; une clé ajoutée côté serveur prend celui par défaut
const _pictosEquipement = {
  'four': Picto.four,
  'micro_ondes': Picto.microOndes,
  'airfryer': Picto.airfryer,
  'robot_cuiseur': Picto.robotCuiseur,
  'autocuiseur': Picto.autocuiseur,
  'mijoteuse': Picto.mijoteuse,
  'mixeur': Picto.mixeur,
  'blender': Picto.blender,
  'robot_patissier': Picto.robotPatissier,
  'plancha': Picto.plancha,
  'cuiseur_vapeur': Picto.cuiseurVapeur,
};
const _pictosLieu = {'marche': Picto.marche, 'supermarche': Picto.supermarche, 'drive': Picto.drive};

List<int> joursOffDe(Json reglages) => [for (final j in reglages['jours_off'] as List? ?? const []) (j as num).toInt()];

// Les 7 jours en puces abrégées, lues en entier : deux lignes au lieu de trois
class PucesJours extends StatelessWidget {
  const PucesJours({super.key, required this.id, required this.choisi, required this.onChoix, this.actif, this.plusieurs = false});

  // préfixe des identifiants Maestro : choix-jour-session → choix-jour-session-samedi
  final String id;
  final bool Function(int jour) choisi;
  final void Function(int jour, bool oui) onChoix;
  final bool Function(int jour)? actif;
  // des cases à cocher plutôt qu'un choix unique
  final bool plusieurs;

  static Widget _nom(int j) => Text(majuscule(joursCourts[j - 1]), semanticsLabel: majuscule(jours[j - 1]));

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (var j = 1; j <= 7; j++)
        Semantics(
          key: ValueKey('$id-${joursId[j - 1]}'),
          identifier: '$id-${joursId[j - 1]}',
          child: plusieurs
              ? FilterChip(label: _nom(j), selected: choisi(j), onSelected: actif?.call(j) ?? true ? (oui) => onChoix(j, oui) : null)
              : ChoiceChip(label: _nom(j), selected: choisi(j), onSelected: (oui) => onChoix(j, oui)),
        ),
    ],
  );
}

// Le jour de la session ; le plan couvre les 7 jours qui suivent
class JourSession extends StatelessWidget {
  const JourSession({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PucesJours(id: 'choix-jour-session', choisi: (j) => s.jourSession == j, onChoix: (j, _) => run(context, () => s.regler({'jour_session': j}))),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            context.t.orgRepasPrepares(jours[departDe(s.jourSession) - 1], jours[s.jourSession - 1]),
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

// Les jours où le foyer ne mange pas le plan : personne n'y est servi, les grilles de chacun restent telles quelles
class JoursOff extends StatelessWidget {
  const JoursOff({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final off = joursOffDe(s.reglages);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.t.orgJoursOffAide, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 8),
        PucesJours(
          id: 'jour-off',
          plusieurs: true,
          choisi: off.contains,
          // au moins un jour reste au plan
          actif: (j) => off.contains(j) || off.length < 6,
          onChoix: (j, oui) => run(context, () => s.regler({'jours_off': oui ? ([...off, j]..sort()) : [...off.where((x) => x != j)]})),
        ),
      ],
    );
  }
}

// Le jour et le lieu des courses ; toucher le jour choisi le retire
class CoursesChoix extends StatelessWidget {
  const CoursesChoix({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final r = s.reglages;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SousTitre(context.t.orgQuelJourCourses),
        PucesJours(id: 'choix-jour-courses', choisi: (j) => r['jour_courses'] == j, onChoix: (j, oui) => run(context, () => s.regler({'jour_courses': oui ? j : null}))),
        SousTitre(context.t.orgOuCourses),
        Tuiles(
          colonnes: 2,
          children: [
            for (final MapEntry(:key, value: l) in s.referentiel.lieuxCourses.entries)
              TuileChoix(
                id: 'lieu-courses-$key',
                picto: _pictosLieu[key] ?? Picto.courses,
                nom: l.libelle,
                choisi: r['lieu_courses'] == key,
                onTap: () => run(context, () => s.regler({'lieu_courses': r['lieu_courses'] == key ? null : key})),
              ),
          ],
        ),
        SousTitre(context.t.orgOuHabites),
        const PaysChoix(),
      ],
    );
  }
}

// Les appareils du foyer en tuiles à cocher : les recettes n'utilisent que ceux-là
class EquipementChoix extends StatelessWidget {
  const EquipementChoix({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final choisis = List<String>.from(s.reglages['equipement'] ?? const []);
    return Tuiles(
      colonnes: 3,
      children: [
        for (final MapEntry(:key, value: e) in s.referentiel.equipements.entries)
          TuileChoix(
            id: 'equipement-${key.replaceAll('_', '-')}',
            picto: _pictosEquipement[key] ?? Picto.four,
            nom: e.libelle,
            detail: e.exemples,
            choisi: choisis.contains(key),
            onTap: () => run(context, () => s.regler({'equipement': choisis.contains(key) ? [...choisis.where((x) => x != key)] : [...choisis, key]})),
          ),
      ],
    );
  }
}

// une grille de tuiles de même taille, une ligne après l'autre ; deux colonnes de moins sur un écran étroit ou en grand texte
class Tuiles extends StatelessWidget {
  const Tuiles({super.key, required this.colonnes, required this.children});

  final int colonnes;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final n = c.maxWidth < 120.0 * colonnes ? (colonnes - 1).clamp(1, colonnes) : colonnes;
      return Column(
        children: [
          for (var i = 0; i < children.length; i += n) ...[
            if (i > 0) const SizedBox(height: 8),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = i; j < i + n; j++) ...[
                    if (j > i) const SizedBox(width: 8),
                    Expanded(child: j < children.length ? children[j] : const SizedBox()),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

// Une tuile illustrée qu'on choisit au toucher ; la coche double la couleur
class TuileChoix extends StatelessWidget {
  const TuileChoix({super.key, required this.id, required this.picto, required this.nom, required this.choisi, required this.onTap, this.detail});

  final String id;
  final Picto picto;
  final String nom;
  final String? detail;
  final bool choisi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final encre = choisi ? scheme.onSecondaryContainer : scheme.onSurface;
    return Semantics(
      identifier: id,
      button: true,
      selected: choisi,
      label: detail == null ? nom : '$nom, $detail',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: choisi ? scheme.secondaryContainer : scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: Arrondi.moyen, side: BorderSide(color: choisi ? scheme.primary : scheme.outlineVariant, width: choisi ? 2 : 1)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 112),
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Center(child: PictoImage(picto, taille: 48)),
                      const SizedBox(height: 8),
                      Text(nom, textAlign: TextAlign.center, style: theme.textTheme.labelLarge?.copyWith(color: encre)),
                      if (detail != null) Text(detail!, textAlign: TextAlign.center, style: theme.textTheme.bodySmall?.copyWith(color: choisi ? encre : scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                if (choisi) Positioned(top: 6, right: 6, child: Icon(LucideIcons.circleCheck, size: 20, color: scheme.primary)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
