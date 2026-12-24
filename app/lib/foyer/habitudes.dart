import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/mots.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../semaine/bandes.dart' show texteAgrandi;
import 'pays.dart';

// Les habitudes du foyer, en bandes pleine largeur : le questionnaire et Foyer → Organisation montrent les mêmes.
// Chaque widget porte sa marge : on les pose dans une page sans marge latérale.
const margeBande = EdgeInsets.symmetric(horizontal: 20);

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

typedef _Appareil = MapEntry<String, ({String libelle, String? exemples})>;

class TitreBande extends StatelessWidget {
  const TitreBande(this.texte, {super.key});

  final String texte;

  @override
  Widget build(BuildContext context) => Semantics(container: true, header: true, child: Text(texte, textScaler: echelleTitre(context), style: Theme.of(context).textTheme.headlineSmall));
}

// Les 7 jours en toutes lettres ; id : préfixe des identifiants Maestro (choix-jour-session → choix-jour-session-samedi)
class JoursMots extends StatelessWidget {
  const JoursMots({super.key, required this.id, required this.choisis, required this.onChoisir, this.actif, this.plusieurs = false});

  final String id;
  final Set<int> choisis;
  final ValueChanged<int> onChoisir;
  final bool Function(int jour)? actif;
  final bool plusieurs;

  @override
  Widget build(BuildContext context) => ChoixMots<int>(
    [for (var j = 1; j <= 7; j++) (valeur: j, texte: jours[j - 1], id: '$id-${joursId[j - 1]}', lu: null)],
    choisis: choisis,
    plusieurs: plusieurs,
    actif: actif,
    onChoisir: onChoisir,
  );
}

// Le jour de la session ; le plan couvre les 7 jours qui suivent
class JourSession extends StatelessWidget {
  const JourSession({super.key, this.placeADroite = 0});

  // le questionnaire pose une cocotte à droite de la phrase
  final double placeADroite;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Padding(
      padding: margeBande,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          JoursMots(id: 'choix-jour-session', choisis: {s.jourSession}, onChoisir: (j) => run(context, () => s.regler({'jour_session': j}))),
          const SizedBox(height: 10),
          Padding(
            padding: EdgeInsets.only(right: texteAgrandi(context) ? 0 : placeADroite),
            child: Text(context.t.orgRepasPrepares(jours[departDe(s.jourSession) - 1], jours[s.jourSession - 1]), style: Theme.of(context).textTheme.bodyLarge),
          ),
        ],
      ),
    );
  }
}

// Les jours où le foyer ne mange pas le plan : personne n'y est servi, les repas de chacun restent tels quels
class JoursOff extends StatelessWidget {
  const JoursOff({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final off = joursOffDe(s.reglages);
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TitreBande(context.t.qJoursSansPlan),
            const SizedBox(height: 4),
            Text(context.t.orgJoursOffAide, style: Theme.of(context).textTheme.bodyLarge),
            JoursMots(
              id: 'jour-off',
              plusieurs: true,
              choisis: off.toSet(),
              // au moins un jour reste au plan
              actif: (j) => off.contains(j) || off.length < 6,
              onChoisir: (j) => run(context, () => s.regler({'jours_off': off.contains(j) ? [...off.where((x) => x != j)] : ([...off, j]..sort())})),
            ),
          ],
        ),
      ),
    );
  }
}

// Le jour et le lieu des courses ; toucher ce qui est choisi le retire
class CoursesChoix extends StatelessWidget {
  const CoursesChoix({super.key, this.remplir = false});

  // les lieux prennent la hauteur qui reste, dans un parent de hauteur connue
  final bool remplir;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final r = s.reglages;
    final lieux = s.referentiel.lieuxCourses.entries.toList();
    final colonnes = texteAgrandi(context) ? 1 : 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: margeBande,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TitreBande(context.t.orgQuelJourCourses),
              JoursMots(id: 'choix-jour-courses', choisis: {?(r['jour_courses'] as num?)?.toInt()}, onChoisir: (j) => run(context, () => s.regler({'jour_courses': r['jour_courses'] == j ? null : j}))),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < lieux.length; i += colonnes)
          _rangee([
              for (final MapEntry(:key, value: l) in lieux.sublist(i, min(i + colonnes, lieux.length)))
                Expanded(
                  child: _Lieu(
                    key: ValueKey('lieu-courses-$key'),
                    identifier: 'lieu-courses-$key',
                    picto: _pictosLieu[key] ?? Picto.courses,
                    nom: l.libelle,
                    choisi: r['lieu_courses'] == key,
                    onTap: () => run(context, () => s.regler({'lieu_courses': r['lieu_courses'] == key ? null : key})),
                  ),
                ),
          ]),
        const PaysChoix(),
      ],
    );
  }

  Widget _rangee(List<Widget> lieux) {
    final rangee = Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: lieux);
    return remplir ? Expanded(child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 150), child: rangee)) : SizedBox(height: 158, child: rangee);
  }
}

// Un lieu de courses : son dessin sort du coin ; choisi, il prend sa couleur, des lettres rondes et un trait.
class _Lieu extends StatelessWidget {
  const _Lieu({super.key, required this.identifier, required this.picto, required this.nom, required this.choisi, required this.onTap});

  final String identifier, nom;
  final Picto picto;
  final bool choisi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final encre = theme.colorScheme.onSurface;
    return Semantics(
      identifier: identifier,
      button: true,
      selected: choisi,
      label: nom,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: choisi ? Teinte.ciel.de(context) : theme.colorScheme.surface,
        child: InkWell(
          onTap: onTap,
          child: ClipRect(
            child: Stack(
              children: [
                Positioned(right: -8, bottom: -8, child: PictoImage(picto, taille: 118)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: choisi ? encre : Colors.transparent, width: 5))),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(nom, style: choisi ? theme.textTheme.headlineSmall?.copyWith(fontSize: 23, height: 1.1) : theme.textTheme.titleMedium?.copyWith(fontSize: 18, height: 1.4)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Les appareils du foyer, posés sur leurs étagères : en haut ceux qu'il a, dessous ceux à ajouter ; les recettes n'utilisent que les siens.
class EquipementChoix extends StatelessWidget {
  const EquipementChoix({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final choisis = List<String>.from(s.reglages['equipement'] ?? const []);
    final tous = s.referentiel.equipements.entries.toList();
    final siens = tous.where((e) => choisis.contains(e.key)).toList();
    final autres = tous.where((e) => !choisis.contains(e.key)).toList();
    final grand = texteAgrandi(context);
    void basculer(String cle) => run(context, () => s.regler({'equipement': choisis.contains(cle) ? [...choisis.where((x) => x != cle)] : [...choisis, cle]}));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColoredBox(
          color: Teinte.pois.de(context),
          child: Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(padding: margeBande, child: TitreBande(context.t.equChoisis)),
                if (siens.isEmpty)
                  Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 8), child: Text(context.t.equRien, style: theme.textTheme.bodyLarge))
                else
                  _Etageres(siens, choisi: true, onTap: basculer, colonnes: siens.length <= 2 || grand ? 2 : 3, taille: siens.length <= 2 ? 92 : 74, planche: 12),
              ],
            ),
          ),
        ),
        if (autres.isNotEmpty) ...[
          Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 0), child: Text(context.t.equAutres, style: theme.textTheme.titleMedium)),
          _Etageres(autres, choisi: false, onTap: basculer, colonnes: grand ? 2 : (MediaQuery.textScalerOf(context).scale(10) > 10.5 ? 3 : 4), taille: 58, planche: 7),
        ],
        // les marques qu'on a chez soi, sous les étagères : elles déborderaient de leur place
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Text(
            [for (final e in tous) if (e.value.exemples != null) '${e.value.libelle}\u00a0: ${e.value.exemples}'].join('\n'),
            style: theme.textTheme.bodyMedium,
          ),
        ),
      ],
    );
  }
}

// Des étagères : le dessin posé sur la planche, le nom dessous ; la planche court jusqu'au bout même quand la rangée n'est pas pleine.
class _Etageres extends StatelessWidget {
  const _Etageres(this.appareils, {required this.choisi, required this.onTap, required this.colonnes, required this.taille, required this.planche});

  final List<_Appareil> appareils;
  final bool choisi;
  final void Function(String cle) onTap;
  final int colonnes;
  final double taille, planche;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < appareils.length; i += colonnes)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var j = i; j < i + colonnes; j++) Expanded(child: j < appareils.length ? _appareil(context, appareils[j]) : _surPlanche(context, null)),
          ],
        ),
    ],
  );

  Widget _surPlanche(BuildContext context, Picto? picto) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(height: taille + 6, child: picto == null ? null : Align(alignment: Alignment.bottomCenter, child: PictoImage(picto, taille: taille))),
      ColoredBox(color: Theme.of(context).colorScheme.onSurface, child: SizedBox(height: planche)),
    ],
  );

  Widget _appareil(BuildContext context, _Appareil e) {
    final theme = Theme.of(context);
    final id = 'equipement-${e.key.replaceAll('_', '-')}';
    final exemples = e.value.exemples;
    return Semantics(
      key: ValueKey(id),
      identifier: id,
      button: true,
      selected: choisi,
      label: exemples == null ? e.value.libelle : '${e.value.libelle}, $exemples',
      onTap: () => onTap(e.key),
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onTap(e.key),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _surPlanche(context, _pictosEquipement[e.key] ?? Picto.four),
            Padding(
              padding: const EdgeInsets.fromLTRB(1, 5, 1, 4),
              child: Text(e.value.libelle, textAlign: TextAlign.center, style: theme.textTheme.titleSmall?.copyWith(height: 1.1)),
            ),
          ],
        ),
      ),
    );
  }
}
