import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/feuille.dart';
import '../core/messages.dart';
import '../core/mots.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../foyer/assistant.dart';
import '../l10n/l10n.dart';
import 'absences.dart';
import 'avant_de_valider.dart';
import 'bande_aujourdhui.dart';
import 'bande_blocage.dart';
import 'barre_choix.dart';
import 'composition.dart';
import 'feuille_plat.dart';
import 'idees.dart';
import 'noter.dart';
import 'remplacer.dart';
import 'selection.dart';
import 'tuile_plat.dart';

class Choix extends StatefulWidget {
  const Choix(this.week, {super.key, required this.onValide, required this.onCourses, this.onAnnuler});

  final Json week;
  // la semaine validée s'affiche (Ma semaine) ; onCourses ouvre l'onglet Courses
  final VoidCallback onValide;
  final VoidCallback onCourses;
  // seulement quand on modifie une semaine déjà validée
  final VoidCallback? onAnnuler;

  @override
  State<Choix> createState() => _ChoixState();
}

class _ChoixState extends State<Choix> {
  // portions affichées tout de suite, avant la réponse du serveur
  final Map<String, int> local = {};
  int envoi = 0;
  // la semaine proposée (sans LLM) en cours, ou pourquoi elle n'a pas pu l'être
  bool proposition = false;
  String? erreurProposition;
  bool rienNeTient = false;
  // le serveur a nommé le réglage qui bloque
  bool reglageEnCause = false;
  // celle de la dernière demande : un refus écrit dans l'autre langue ne se montre pas
  String langueDemandee = '';
  // la proposition est arrivée : une semaine relue vide ensuite est une lecture partie avant elle
  bool _proposee = false;
  bool validation = false;
  // ce que la dernière proposition a mis dans la semaine
  String? annonce;
  // l'envie d'un toucher qui a composé la semaine proposée en cours
  String? envie;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final s = AppScope.of(context);
      // une semaine vide s'ouvre sur une semaine complète proposée, sans bouton à chercher
      if ((widget.week['propositions'] as List).isEmpty && !s.proposees.contains(widget.week['semaine'])) proposer();
    });
  }

  @override
  void didUpdateWidget(covariant Choix oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Cuisine ou un retour dans l'app relisent la semaine au démarrage : partie avant la proposition, la réponse vide peut arriver après elle
    if (_proposee && (widget.week['propositions'] as List).isEmpty && (oldWidget.week['propositions'] as List).isNotEmpty) {
      _proposee = false;
      final s = AppScope.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) => s.charger(widget.week['semaine'] as String).catchError((_) {}));
    }
  }

  // favoris d'abord, puis le catalogue, dans le budget : déterministe, sans LLM ; remet à zéro la sélection de la semaine
  Future<void> proposer([String? nouvelle]) async {
    final s = AppScope.of(context);
    final t = context.t;
    final id = widget.week['semaine'] as String;
    s.proposees.add(id);
    setState(() {
      envie = nouvelle;
      proposition = true;
      langueDemandee = t.localeName;
      erreurProposition = null;
      rienNeTient = false;
    });
    try {
      final w = await s.guard(() => s.api.post('/semaines/$id/proposer', {'envie': ?nouvelle})) as Json;
      s.setWeek(w);
      _proposee = true;
      final plats = List<Json>.from(w['propositions']).where((p) => (p['portions'] as int) > 0).length;
      // quelqu'un emporte son repas : le serveur a gardé des plats qui se mettent en boîte
      final boites = (w['pour_les_boites'] as List?)?.length ?? 0;
      // sous le titre et non en message : il couvrirait les plats et le bouton de l'assistant
      if (!mounted) return;
      annonce = boites > 0 ? t.semSemaineProposeeBoites(t.semPlats(plats), t.semPlats(boites)) : t.semSemaineProposee(t.semPlats(plats));
      annoncer(annonce!);
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          erreurProposition = e.raison ?? e.toString();
          rienNeTient = e.status == 422;
          reglageEnCause = e.raison != null;
        });
      }
    } on Exception {
      if (mounted) setState(() => erreurProposition = t.pasDeConnexion);
    }
    if (mounted) setState(() => proposition = false);
  }

  // les idées de l'assistant arrivent par le MCP : on relit la semaine et les recettes au retour
  Future<void> ideesDeLAssistant() async {
    final s = AppScope.of(context);
    await ouvrirAssistant(context, widget.week);
    if (!mounted) return;
    // le refus de la proposition catalogue date d'avant : les idées de l'assistant le remplacent
    setState(() {
      erreurProposition = null;
      rienNeTient = false;
    });
    await s.refresh();
  }

  Future<void> choisir(String id, int portions) async {
    final s = AppScope.of(context);
    final t = context.t;
    setState(() => local[id] = portions);
    final n = ++envoi;
    await run(context, () async {
      final w = await s.api.put('/semaines/${widget.week['semaine']}/recettes/$id', {'portions': portions}) as Json;
      if (n != envoi) return;
      s.setWeek(w);
      // la valeur et les totaux de la barre changent loin du bouton touché : TalkBack les lit d'un coup
      final propositions = List<Json>.from(w['propositions']);
      final nom = propositions.where((p) => p['recette']['id'] == id).firstOrNull?['recette']['nom'] ?? s.recette(id)?['nom'];
      final total = propositions.fold<int>(0, (t, p) => t + (p['portions'] as int));
      final cout = w['apercu']?['cout'] as num?;
      final dit = portionsDe(portions);
      annoncer(cout == null ? t.semAnnonceSelection('$nom', dit, '$total', '${w['objectif']}') : t.semAnnonceSelectionCout('$nom', dit, '$total', '${w['objectif']}', '${cout.round()}'));
    });
    // la dernière réponse fait foi, y compris quand elle échoue : on revient à ce que le serveur a
    if (n == envoi && mounted) setState(local.clear);
  }

  // le soir où la recette est cuisinée, null pour la session ; ses portions ne changent pas
  Future<void> choisirJour(String id, int portions, int? jour) async {
    final s = AppScope.of(context);
    await run(context, () => s.choisir(widget.week['semaine'] as String, id, portions, jour: jour));
  }

  Future<void> valider() async {
    final s = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final t = context.t;
    // on reste sur Semaine : « Voir » ouvre les courses depuis le SnackBar
    final onCourses = widget.onCourses;
    final onValide = widget.onValide;
    setState(() => validation = true);
    await run(context, () async {
      final inchange = await s.valider(widget.week['semaine'] as String);
      onValide();
      messenger.showSnackBar(
        snack(
          inchange ? t.semRienChange : t.semCoursesPretes,
          action: SnackBarAction(label: t.semVoir, onPressed: onCourses),
        ),
      );
    });
    if (mounted) setState(() => validation = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = AppScope.of(context);
    final theme = Theme.of(context);
    final week = widget.week;
    if (proposition) return CompositionEnCours(budget: week['budget'] as num);
    final lisible = langueDemandee == t.localeName;
    // illisible, il ne cache pas une semaine remplie entre-temps sur un autre téléphone : réessayer la remplacerait
    if (erreurProposition case final raison? when lisible || (week['propositions'] as List).isEmpty) {
      return Column(
        children: [
          // le repas du jour reste lisible pendant qu'on prépare la semaine d'après
          const AujourdhuiAilleurs(),
          Expanded(child: CompositionImpossible(raison: lisible ? raison : null, rienNeTient: lisible && rienNeTient, reglage: reglageEnCause, onAssistant: ideesDeLAssistant, onReessayer: proposer, onChoisir: () => setState(() => erreurProposition = null))),
        ],
      );
    }
    final semaine = week['semaine'] as String;
    final choix = SelectionSemaine(s, week, local);
    // aimé par quelqu'un, pas recalé par un autre, et pas déjà mangé la semaine dernière
    final recents = {for (final p in List<Json>.from(s.semaineDe(shiftWeek(semaine, -1))?['menu']?['plats'] ?? const [])) p['id']};
    // les aimées déjà choisies d'abord, toutes ; puis d'autres jusqu'à 5
    final lesAimees = s.recettes.where((r) => !recents.contains(r['id'])).where(aimeeDuFoyer).toList();
    final aimeesChoisies = lesAimees.where(choix.enregistree).toList();
    final aimees = [...aimeesChoisies, ...lesAimees.where((r) => !choix.enregistree(r)).take(max(0, 5 - aimeesChoisies.length))];
    final idsAimees = aimees.map((r) => r['id']).toSet();
    // une seule grille : les aimées d'abord, puis les idées de la semaine
    final plats = [...aimees, for (final p in choix.propositions.values) if (!idsAimees.contains(p['recette']['id'])) s.recette(p['recette']['id']) ?? p['recette'] as Json];
    // le pas du foyer (besoin le plus fréquent d'un créneau) règle −/+ et l'ajout ; 2 par défaut pour une semaine jamais recalculée
    final pas = (week['pas'] as num?)?.round() ?? 2;

    Widget tuile(Json r, Teinte teinte) {
      final id = r['id'] as String;
      final jour = choix.propositions[id]?['jour'] as int?;
      return TuilePlat(
        r,
        key: ValueKey(id),
        teinte: teinte,
        portions: choix.portions(id),
        pas: pas,
        alertes: choix.alertes(r),
        aimee: idsAimees.contains(id),
        soir: choix.portions(id) > 0 && jour != null ? t.semCuissonSoir(jours[jour - 1]) : null,
        onPortions: (n) => n == 0 ? retirerAvecAnnuler(context, semaine, id, r['nom'] as String, choix.portions(id), (n) => choisir(id, n)) : choisir(id, n),
        onOuvrir: () => ouvrirPlat(
          context,
          semaine: semaine,
          id: id,
          teinte: teinte,
          pas: pas,
          portions: () => SelectionSemaine(s, s.semaineDe(semaine)!, local).portions(id),
          alertes: () => SelectionSemaine(s, s.semaineDe(semaine)!, local).alertes(r),
          onPortions: (n) => choisir(id, n),
          onJour: (jour) => choisirJour(id, SelectionSemaine(s, s.semaineDe(semaine)!, local).portions(id), jour),
        ),
      );
    }

    final envies = List<Json>.from(week['envies'] ?? const []);
    final blocages = choix.blocages(t);
    final allergies = [for (final a in List<Json>.from(week['apercu']?['allergies'] ?? const [])) if (a['ok'] == true) a];

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: s.refresh,
            child: ListView(
              // la place d'un message sous la dernière ligne : le bouton de l'assistant se touche toujours
              padding: const EdgeInsets.only(bottom: 80),
              children: [
                for (final b in blocages)
                  BandeBlocage(
                    titre: b.titre,
                    details: b.details,
                    plat: b.plat,
                    onRetirer: b.plat == null ? null : () => choisir(b.plat!, 0),
                    onRemplacer: b.plat == null ? null : () => remplacer(context, semaine, choix.propositions[b.plat]!['recette'] as Json),
                  ),
                const AujourdhuiAilleurs(),
                const ComposerEnCours(),
                Jonction(week),
                LigneAbsents(week),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Semantics(header: true, child: Text(switch (s.jourDeSession(week)) { final jour? => t.semOnCuisineQuoi(jour), _ => t.semOnCuisineQuoiSansJour }, textScaler: echelleTitre(context), style: theme.textTheme.displaySmall)),
                      if (annonce case final a? when lisible) Text(a, style: theme.textTheme.bodyLarge),
                      for (final a in allergies) Text(t.semAllergiePlatsChoisis(a['titre'] as String, (a['detail'] as String).replaceFirst(RegExp(r'\.$'), '')), style: theme.textTheme.bodyLarge),
                    ],
                  ),
                ),
                // une ligne qui défile : les plats restent visibles dessous
                if (envies.isNotEmpty)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: Row(
                      spacing: 16,
                      children: [
                        Text(t.semEnvieDe, style: theme.textTheme.titleMedium),
                        ChoixMots([for (final e in envies) (valeur: e['id'] as String, texte: e['libelle'] as String, id: 'envie-${e['id']}', lu: null)], choisis: {?envie}, onChoisir: proposer),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                if (plats.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), child: Text(t.semPasIdees, style: theme.textTheme.bodyLarge)) else GrillePlats(plats, tuile),
                const SejourProche(),
                // noter la semaine passée : depuis l'active seulement, après les plats à choisir
                if (semaine == s.semaine) const Noter(),
                const SizedBox(height: 8),
                ActionFeuille(LucideIcons.bookOpen, t.semToutesRecettes, id: 'toutes-recettes', onTap: () => bibliotheque(context, choix.portions, choisir, pas)),
                ActionFeuille(LucideIcons.sparkles, t.semIdeesAssistant, id: 'idees-assistant', onTap: ideesDeLAssistant),
              ],
            ),
          ),
        ),
        BandeMesuree(
          child: BarreChoix(
          week,
          total: choix.total,
          plats: choix.plats,
          enAttente: local.isNotEmpty,
          validation: validation,
          aCorriger: blocages.isEmpty ? null : (blocages.every((b) => b.plat != null) ? t.semPlatsARetirer({for (final b in blocages) b.plat}.length) : t.semACorriger),
          onValider: () => ouvrirAvantDeValider(context, widget.week, valider),
          onAnnuler: widget.onAnnuler,
        ),
        ),
      ],
    );
  }
}
