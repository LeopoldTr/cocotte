import 'dart:math';


import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../core/weeks.dart';
import '../foyer/assistant.dart';
import '../l10n/l10n.dart';
import 'absences.dart';
import 'bande_aujourdhui.dart';
import 'barre_choix.dart';
import 'carte_recette.dart';
import 'envies.dart';
import 'idees.dart';
import 'jour_cuisson.dart';
import 'noter.dart';
import 'proposition.dart';
import 'semaine_page.dart';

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
  // la proposition est arrivée : une semaine relue vide ensuite est une lecture partie avant elle
  bool _proposee = false;
  bool validation = false;
  // l'envie d'un toucher qui a composé la semaine proposée en cours
  String? envie;
  // une carte par idée, gardée d'un affichage à l'autre
  final Map<String, GlobalKey> _cardKeys = {};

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
    final messenger = ScaffoldMessenger.of(context);
    final t = context.t;
    final id = widget.week['semaine'] as String;
    s.proposees.add(id);
    setState(() {
      envie = nouvelle;
      proposition = true;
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
      messenger.showSnackBar(snack(boites > 0 ? t.semSemaineProposeeBoites(t.semPlats(plats), t.semPlats(boites)) : t.semSemaineProposee(t.semPlats(plats))));
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          erreurProposition = e.toString();
          rienNeTient = e.status == 422;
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
    // revalider une semaine où des étapes sont déjà faites les réorganiserait : on prévient avant
    if (!await confirmerRecalcul(context, widget.week['menu']) || !mounted) return;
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
    final propositions = {for (final p in List<Json>.from(week['propositions'])) p['recette']['id'] as String: p};
    int portions(String id) => local[id] ?? (propositions[id]?['portions'] as int? ?? 0);
    // aimé par quelqu'un, pas recalé par un autre, et pas déjà mangé la semaine dernière
    final recents = {for (final p in List<Json>.from(s.semaineDe(shiftWeek(week['semaine'] as String, -1))?['menu']?['plats'] ?? const [])) p['id']};
    bool choisie(Json r) => (propositions[r['id']]?['portions'] as int? ?? 0) > 0;
    // les aimées déjà choisies d'abord, toutes ; puis d'autres jusqu'à 5
    final lesAimees = s.recettes.where((r) => !recents.contains(r['id'])).where(aimeeDuFoyer).toList();
    final aimeesChoisies = lesAimees.where(choisie).toList();
    final aimees = [...aimeesChoisies, ...lesAimees.where((r) => !choisie(r)).take(max(0, 5 - aimeesChoisies.length))];
    final idsAimees = aimees.map((r) => r['id']).toSet();
    final idees = propositions.values.where((p) => !idsAimees.contains(p['recette']['id'])).map((p) => s.recette(p['recette']['id']) ?? p['recette'] as Json);
    final total = {...propositions.keys, ...local.keys}.fold<int>(0, (sum, id) => sum + portions(id));
    final erreurs = textes(week['apercu']?['erreurs'], bloquants: true);
    // un soir de cuisson où personne ne dîne, ou trop tard pour ses portions : sous sa carte, sans bloquer
    final soirs = textes(week['apercu']?['alertes']);
    // le pas du foyer (besoin le plus fréquent d'un créneau) règle −/+ et l'ajout ; 2 par défaut pour une semaine jamais recalculée
    final pas = (week['pas'] as num?)?.round() ?? 2;

    Widget carte(Json r) => CarteRecette(
      r,
      key: _cardKeys.putIfAbsent(r['id'] as String, GlobalKey.new),
      portions: portions(r['id']),
      pas: pas,
      // ponytail: la recette se reconnaît à son nom dans les erreurs et les soirs mal choisis du serveur ; un format qui l'omettrait ne perd que cette phrase
      alertes: [...List<String>.from(propositions[r['id']]?['alertes'] ?? const []), ...soirs.where((e) => e.contains(r['nom']))],
      bloque: portions(r['id']) > 0 && erreurs.any((e) => e.contains(r['nom'])),
      onPortions: (n) => choisir(r['id'], n),
      onRemplacer: choisie(r) ? () => remplacer(context, week['semaine'] as String, r) : null,
      cuisson: JourCuisson(
        week,
        nom: r['nom'] as String,
        jour: propositions[r['id']]?['jour'] as int?,
        onJour: (jour) => choisirJour(r['id'] as String, portions(r['id']), jour),
        maintenant: s.maintenant,
      ),
    );
    Widget titre(String texte, [Widget? action]) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 0, 4),
      child: Row(
        children: [
          Expanded(
            child: Semantics(header: true, child: Text(texte, style: theme.textTheme.titleLarge)),
          ),
          ?action,
        ],
      ),
    );

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: s.refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                ClipRRect(borderRadius: Arrondi.grand, child: const AujourdhuiAilleurs()),
                ClipRRect(borderRadius: Arrondi.grand, child: LigneAbsents(week)),
                ClipRRect(borderRadius: Arrondi.grand, child: const SejourProche()),
                // noter la semaine passée : depuis l'active seulement
                if (week['semaine'] == s.semaine) const Noter(),
                if (aimees.isNotEmpty) ...[titre(t.semTuAsAime), for (final r in aimees) carte(r)],
                titre(t.semNouvellesIdees),
                PucesEnvie(
                  envies: List<Json>.from(week['envies'] ?? const []),
                  choisie: envie,
                  actif: !proposition,
                  onEnvie: proposer,
                ),
                if (!rienNeTient)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      identifier: 'idees-assistant',
                      child: TextButton.icon(icon: const Icon(LucideIcons.sparkles), label: Text(t.semIdeesAssistant), onPressed: ideesDeLAssistant),
                    ),
                  ),
                // à la place de l'état vide : la proposition qui arrive, ou pourquoi elle n'a pas pu se faire
                if (proposition || erreurProposition != null)
                  CarteProposition(enCours: proposition, erreur: erreurProposition, rienNeTient: rienNeTient, onAssistant: ideesDeLAssistant, onReessayer: proposer),
                for (final r in idees) carte(r),
                if (idees.isEmpty && !proposition && erreurProposition == null) EmptyCard(t.semPasIdees),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(LucideIcons.bookOpen),
                    label: Text(t.semToutesRecettes),
                    onPressed: () => bibliotheque(context, portions, choisir, pas),
                  ),
                ),
              ],
            ),
          ),
        ),
        BarreChoix(week, total: total, enAttente: local.isNotEmpty, validation: validation, onValider: valider, onAnnuler: widget.onAnnuler),
      ],
    );
  }
}
