import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/bande.dart';
import '../core/crans.dart';
import '../core/mots.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import '../recettes/allergies.dart' show enumerer;
import '../semaine/bandes.dart' show texteAgrandi;
import 'activite.dart';
import 'assistant.dart';
import 'compte.dart';
import 'habitudes.dart';
import 'membres.dart';
import 'profil_champs.dart';
import 'progression.dart';
import 'rappels_page.dart';
import 'reglages.dart';
import 'sous_page.dart';
import 'table.dart';

// le nom d'un réglage dans « a modifié les réglages : budget, … » ; une clé ajoutée côté serveur s'affiche telle quelle
String _nomReglage(String cle) {
  final t = traduction;
  return switch (cle) {
    'budget_max' => t.reglageBudget,
    'session_max_min' => t.reglageDuree,
    'jour_session' => t.reglageJourSession,
    'cuisiniers' => t.reglageCuisiniers,
    'congelateur' => t.reglageCongelateur,
    'jours_off' => t.reglageJoursOff,
    'jour_courses' => t.reglageJourCourses,
    'lieu_courses' => t.reglageLieuCourses,
    'pays' => t.reglagePays,
    'equipement' => t.reglageEquipement,
    'materiel' => t.reglageMateriel,
    'cuisines' => t.reglageCuisines,
    'anti_repetition_semaines' => t.reglageRepetitions,
    'contenants' => t.reglageContenants,
    'lieu' => t.reglageLieu,
    'style' => t.reglageStyle,
    _ => cle,
  };
}

// Un événement du foyer en une phrase : « Sam a rejoint le foyer ».
String phrase(Json e) {
  final t = traduction;
  final qui = '${e['membre']}';
  final details = (e['details'] as Json?) ?? const {};
  final cles = [for (final c in details['cles'] as List? ?? const []) _nomReglage('$c')];
  final nom = '${details['nom'] ?? t.evenementUnePersonne}';
  return switch (e['type']) {
    'rejoint' => t.evenementRejoint(qui),
    'reclame' => t.evenementReclame(qui),
    'ajoute' => t.evenementAjoute(qui, nom),
    'retire' => t.evenementRetire(qui, nom),
    'quitte' => t.evenementQuitte(qui),
    'deconnecte' => t.evenementDeconnecte(qui),
    'renomme' => t.evenementRenomme(qui, '${details['nom'] ?? ''}').trim(),
    'code' => t.evenementCode(qui),
    'reglages' => cles.isEmpty ? t.evenementReglages(qui) : t.evenementReglagesDetail(qui, cles.join(', ')),
    _ => t.evenementAutre(qui),
  };
}

// L'organisation en quelques phrases : « 4 h de cuisine au plus, une personne aux fourneaux. Courses samedi, au supermarché. »
String resumeSession(Json r, Referentiel ref) {
  final t = traduction;
  final off = joursOffDe(r);
  final courses = [if (r['jour_courses'] != null) jours[(r['jour_courses'] as num).toInt() - 1], ?ref.lieuxCourses[r['lieu_courses']]?.resume];
  return [
    t.foyCuisineAuPlus(duree((r['session_max_min'] as num?) ?? 240), (r['cuisiniers'] as num? ?? 1).toInt()),
    if (courses.isNotEmpty) t.foyCourses(courses.join(', ')),
    if (off.isNotEmpty) t.foySansCocotte(enumerer([for (final j in off) jours[j - 1]])),
    if (r['congelateur'] != null) t.foyCongelateur((r['congelateur'] as num).toInt()),
  ].join(' ');
}

// La table et ce qui sert chaque semaine en haut ; le reste en bandes, détaillé au toucher.
class FoyerPage extends StatelessWidget {
  const FoyerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final me = s.me;
    if (me == null) return const SizedBox();
    final t = context.t;
    final grand = texteAgrandi(context);
    final demies = [
      // pas de notifications programmées dans le navigateur
      if (!kIsWeb)
        _BandeSujet(
          id: 'foyer-rappels',
          fond: Theme.of(context).colorScheme.surface,
          picto: Picto.rappel,
          titre: t.foyerRappels,
          texte: s.rappelsCoupes ? t.foyRappelsCoupes : t.foyRappelsPrevus(s.rappelsAVenir.length),
          onTap: () => ouvrirPage(context, (_) => const PageRappels()),
        ),
      _BandeSujet(
        id: 'foyer-inviter',
        fond: Teinte.radis.de(context),
        picto: Picto.inviter,
        titre: t.foyInviter,
        texte: t.foyCode('${me['foyer']['code']}'),
        onTap: () => ouvrirPage(context, (_) => const PageInvitation()),
      ),
    ];
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: RefreshIndicator(
        onRefresh: s.refresh,
        child: ListView(
          padding: sousLaBarre(context, EdgeInsets.zero),
          children: [
            const TableFoyer(),
            const AllergiesFoyer(),
            const _Budget(),
            const AValider(),
            ObjectifDuMois(cle: '${s.week?['semaine']}:${s.week?['menu'] != null}:${s.week?['depense_reelle']}'),
            _BandeSujet(
              id: 'foyer-organisation',
              fond: Teinte.ciel.de(context),
              picto: Picto.toque,
              titre: t.foyNotreJour(jours[s.jourSession - 1]),
              texte: resumeSession(s.reglages, s.referentiel),
              large: true,
              onTap: () => ouvrirSousPage(context, t.foyerOrganisation, const [
                Card(
                  child: Padding(padding: EdgeInsets.all(16), child: Reglages()),
                ),
              ]),
            ),
            if (grand) ...demies else IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final d in demies) Expanded(child: d)])),
            _BandeSujet(id: 'foyer-assistant', fond: Teinte.menthe.de(context), picto: Picto.recettes, titre: t.foyTonAssistant, texte: t.foyTonAssistantTexte, large: true, onTap: () => ouvrirAssistant(context)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Wrap(
                spacing: 26,
                children: [
                  LienSouligne(t.foyQuoiDeNeuf, id: 'foyer-activite', onTap: () => ouvrirPage(context, (_) => const PageActivite())),
                  LienSouligne(t.foyerCompte, id: 'foyer-compte', onTap: () => ouvrirPage(context, (_) => const PageCompte())),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Le budget de la semaine, cran par cran, et le nombre de parts qu'il doit couvrir.
class _Budget extends StatelessWidget {
  const _Budget();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final theme = Theme.of(context);
    final detail = t.foyBudgetPour(portionsParSemaine(s.membres, joursOffDe(s.reglages)));
    return Bande(
      couleur: Teinte.pois.de(context),
      marge: const EdgeInsets.fromLTRB(20, 12, 6, 12),
      child: Crans(
        id: 'budget',
        valeur: (s.reglages['budget_max'] as num?)?.round() ?? 100,
        pas: 5,
        min: 1,
        max: 1000,
        question: t.foyerBudgetSemaine,
        suffixe: '€',
        onValide: (n) => s.regler({'budget_max': n}),
        builder: (context, c) => Row(
          children: [
            Expanded(
              child: c.valeur(
                '${eurosRond(c.n)} $detail',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(eurosRond(c.n), textScaler: echelleTitre(context), style: theme.textTheme.displaySmall),
                    Text(detail, style: theme.textTheme.titleSmall?.copyWith(fontSize: 16)),
                  ],
                ),
              ),
            ),
            c.moins(t.foyBudgetMoins),
            c.plus(t.foyBudgetPlus),
          ],
        ),
      ),
    );
  }
}

// Un sujet du foyer : son nom, où on en est, un dessin ; large, le dessin est à droite et déborde du bord.
class _BandeSujet extends StatelessWidget {
  const _BandeSujet({required this.id, required this.fond, required this.picto, required this.titre, required this.texte, this.large = false, required this.onTap});

  final String id, titre, texte;
  final Color fond;
  final Picto picto;
  final bool large;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textes = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Text(titre, textScaler: echelleTitre(context), style: large ? theme.textTheme.headlineLarge : theme.textTheme.headlineSmall),
        Text(texte, style: theme.textTheme.titleSmall?.copyWith(fontSize: 16, fontWeight: FontWeight.w600)),
      ],
    );
    return Semantics(
      key: ValueKey(id),
      identifier: id,
      button: true,
      child: Material(
        color: fond,
        clipBehavior: Clip.hardEdge,
        child: InkWell(
          onTap: onTap,
          child: large
              ? Stack(
                  children: [
                    Positioned(right: -14, top: 12, child: Transform.rotate(angle: .2, child: PictoImage(picto, taille: 124))),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 132, minWidth: double.infinity),
                      child: Padding(padding: const EdgeInsets.fromLTRB(20, 16, 118, 18), child: textes),
                    ),
                  ],
                )
              : Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 6, children: [PictoImage(picto, taille: 58), textes]),
                ),
        ),
      ),
    );
  }
}

// Durée, jour, jours sans le plan et nombre de cuisiniers, et le budget sauf quand la page Foyer le montre déjà : chaque changement s'enregistre.
class Organisation extends StatelessWidget {
  const Organisation({super.key, this.budget = true, this.jour = true});

  final bool budget;
  // le questionnaire demande le jour sur son propre écran
  final bool jour;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final r = s.reglages;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (budget) ...[
          ChampNombre(label: context.t.foyerBudgetSemaine, suffixe: '€', valeur: r['budget_max'], min: 1, max: 1000, onValide: (n) => s.regler({'budget_max': n})),
          const SizedBox(height: 16),
        ],
        ChampNombre(
          label: context.t.orgDureeMax,
          suffixe: context.t.uniteMin,
          valeur: r['session_max_min'],
          min: 30,
          max: 600,
          onValide: (n) => s.regler({'session_max_min': n}),
        ),
        if (jour) ...[SousTitre(context.t.orgJourSession), const JourSession(), SousTitre(context.t.orgJoursSansPlan), const JoursOff()],
        SousTitre(context.t.orgSeulOuDeux),
        _choix(context, s, 'cuisiniers', {1: (context.t.orgUnCuisinier, 'à-1'), 2: (context.t.orgDeuxCuisiniers, 'à-2')}, 1),
      ],
    );
  }

  // des puces plutôt que des segments : « Dimanche » ne se coupe pas dans une carte étroite ni en grand texte
  static Widget _choix(BuildContext context, AppState s, String cle, Map<int, (String, String)> options, int defaut) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final MapEntry(:key, value: (libelle, id)) in options.entries)
        Semantics(
          key: ValueKey('choix-${cle.replaceAll('_', '-')}-$id'),
          identifier: 'choix-${cle.replaceAll('_', '-')}-$id',
          child: ChoiceChip(
            label: Text(libelle),
            selected: (s.reglages[cle] ?? defaut) == key,
            onSelected: (_) => run(context, () => s.regler({cle: key})),
          ),
        ),
    ],
  );
}
