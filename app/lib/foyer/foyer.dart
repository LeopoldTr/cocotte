import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';
import 'assistant.dart';
import 'compte.dart';
import 'habitudes.dart';
import 'membres.dart';
import 'nom.dart';
import 'profil_champs.dart';
import 'progression.dart';
import 'reglages.dart';
import 'sejours.dart';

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
    'sejour' => t.evenementSejour(qui, nom),
    'dates' => t.evenementDates(qui),
    'annule' => t.evenementAnnule(qui),
    _ => t.evenementAutre(qui),
  };
}

// L'organisation en une ligne : « Dimanche · 240 min max · à 2 · sans plan dim. · courses sam. au marché ».
String resumeSession(Json r, Referentiel ref) {
  final t = traduction;
  final off = joursOffDe(r);
  final courses = [if (r['jour_courses'] != null) joursCourts[(r['jour_courses'] as num).toInt() - 1], ?ref.lieuxCourses[r['lieu_courses']]?.resume];
  return [
    majuscule(jours[(r['jour_session'] as int? ?? 7) - 1]),
    if (r['session_max_min'] != null) t.resumeMinMax((r['session_max_min'] as num).toInt()),
    t.resumeCuisiniers((r['cuisiniers'] as num? ?? 1).toInt()),
    if (off.isNotEmpty) t.resumeSansPlan(off.map((j) => joursCourts[j - 1]).join(', ')),
    if (courses.isNotEmpty) t.resumeCourses(courses.join(' ')),
    if (r['congelateur'] != null) t.resumeCongelateur((r['congelateur'] as num).toInt()),
  ].join('\u00a0· ');
}

// Ce qui sert chaque semaine en haut (personnes, portions, budget) ; le reste en une ligne par sujet, détaillé au toucher.
class FoyerPage extends StatelessWidget {
  const FoyerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final me = s.me;
    if (me == null) return const SizedBox();
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final evenements = List<Json>.from(me['evenements'] ?? const []);
    final rappels = s.rappelsDesFoyers.length;
    return RefreshIndicator(
      onRefresh: s.refresh,
      child: ListView(
        padding: sousLaBarre(context, const EdgeInsets.all(16)),
        children: [
          ObjectifDuMois(cle: '${s.week?['semaine']}:${s.week?['menu'] != null}:${s.week?['depense_reelle']}'),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: Semantics(header: true, child: Text(me['foyer']['nom'], style: theme.textTheme.titleLarge))),
              Semantics(
                identifier: 'renommer-foyer',
                child: IconButton(icon: const Icon(LucideIcons.pencil), tooltip: context.t.foyerRenommer, onPressed: () => renommerFoyer(context)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // l'objectif de la semaine ne se règle plus : il vient des repas de chacun
          // un séjour ne dure pas une semaine : sa semaine compte ses repas
          if (s.sejour == null) Text(context.t.foyerPortionsParSemaine(portionsParSemaine(s.membres, joursOffDe(s.reglages))), style: muted),
          const SizedBox(height: 12),
          // une puce par personne : son profil complet au toucher
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in s.membres)
                ActionChip(
                  avatar: Icon((profilDe(m)['part'] as num) < 1 ? LucideIcons.baby : LucideIcons.user),
                  label: Text(m['id'] == me['membre']?['id'] ? context.t.moiSuffixe(m['nom']) : m['nom']),
                  tooltip: resume(m, s.referentiel),
                  onPressed: () => ouvrirProfil(context, m['id']),
                ),
              ActionChip(
                avatar: const Icon(LucideIcons.userPlus),
                label: Text(context.t.foyerAjouterPersonne),
                onPressed: () async {
                  final m = await ajouterPersonne(context);
                  if (m != null && context.mounted) ouvrirProfil(context, m['id']);
                },
              ),
            ],
          ),
          const SizedBox(height: 24),
          const BandesSejours(),
          const SizedBox(height: 24),
          ChampNombre(label: context.t.foyerBudgetSemaine, suffixe: '€', valeur: s.reglages['budget_max'], min: 1, max: 1000, onValide: (n) => s.regler({'budget_max': n})),
          const AValider(),
          const SizedBox(height: 16),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: const PictoImage(Picto.toque),
                  title: Text(context.t.foyerOrganisation),
                  subtitle: Text(resumeSession(s.reglages, s.referentiel)),
                  trailing: const Icon(LucideIcons.chevronRight),
                  onTap: () => ouvrirSousPage(context, context.t.foyerOrganisation, const [
                    Card(
                      child: Padding(padding: EdgeInsets.all(16), child: Reglages()),
                    ),
                  ]),
                ),
                // pas de notifications programmées dans le navigateur
                if (!kIsWeb)
                  Semantics(
                    identifier: 'foyer-rappels',
                    child: ListTile(
                      leading: PictoImage(Picto.rappel, estompe: s.rappelsCoupes),
                      title: Text(context.t.foyerRappels),
                      subtitle: Text(s.rappelsCoupes ? context.t.foyerRappelsCoupes : context.t.foyerRappelsPrevus(rappels)),
                      trailing: const Icon(LucideIcons.chevronRight),
                      onTap: () => ouvrirSousPage(context, context.t.foyerRappels, const [RappelsReglage()]),
                    ),
                  ),
                const InvitationTile(),
                const AssistantTile(),
                ListTile(
                  leading: const PictoImage(Picto.historique),
                  title: Text(context.t.foyerActivite),
                  subtitle: Text(evenements.isEmpty ? context.t.foyerRienPourLInstant : phrase(evenements.first)),
                  trailing: const Icon(LucideIcons.chevronRight),
                  onTap: () => ouvrirSousPage(context, context.t.foyerActivite, const [Activite()]),
                ),
                Semantics(
                  identifier: 'foyer-compte',
                  child: ListTile(
                  leading: const PictoImage(Picto.compte),
                  title: Text(context.t.foyerCompte),
                  subtitle: Text(context.t.foyerCompteResume),
                  trailing: const Icon(LucideIcons.chevronRight),
                  onTap: () => ouvrirSousPage(context, context.t.foyerCompte, const [CompteFoyer()]),
                ),
                ),
              ],
            ),
          ),
        ],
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
