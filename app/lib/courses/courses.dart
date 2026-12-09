import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'achats.dart';
import 'ajouts.dart';
import 'choix_liste.dart';
import 'conservation.dart';
import 'depense.dart';
import 'ligne.dart';
import 'panier.dart';
import 'repli.dart';

class CoursesPage extends StatefulWidget {
  const CoursesPage({super.key});

  @override
  State<CoursesPage> createState() => _CoursesPageState();
}

// Les coches sont partagées (serveur) ; une coche faite hors ligne est gardée dans une file persistée, rejouée dès que le réseau revient.
class _CoursesPageState extends State<CoursesPage> {
  List<Json> _enAttente = [];
  final _ajout = TextEditingController();
  // cochés en train de se replier dans leur rayon ; la réserve en bas garde la hauteur retirée, sinon une liste défilée jusqu'en bas se recale et tout saute
  final _partants = <String>{};
  final _cles = <String, GlobalKey>{};
  double _reserve = 0;
  final _defilement = ScrollController();
  // une coche reste « en attente » le temps de la requête ; « hors ligne » seulement après un échec
  bool _horsLigne = false;
  // vue mémorisée : « rayon » (par défaut) ou « recette »
  String _vue = 'rayon';

  void _replier(String nom, String cle) {
    final hauteur = _cles[cle]?.currentContext?.size?.height ?? 0;
    setState(() {
      _partants.add(nom);
      _reserve += hauteur;
    });
    Future.delayed(repliDuree, () {
      if (!mounted) return;
      setState(() => _partants.remove(nom));
      // mesuré une fois la ligne sortie de la liste
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(_resserrer);
      });
    });
  }

  // la réserve ne sert qu'à ne pas recaler le défilement : elle fond dès qu'il reste assez de liste sous l'écran
  bool _ajusterReserve(ScrollMetrics m) {
    final enTrop = m.maxScrollExtent - m.pixels;
    if (_reserve > 0 && enTrop > 0) setState(() => _reserve = max(0, _reserve - enTrop));
    return false;
  }

  // replié, on ne garde que la réserve qui tient la position ; au-delà d'une demi-page vide, on la lâche et la liste se recale
  void _resserrer() {
    if (!_defilement.hasClients) return;
    final m = _defilement.position;
    final utile = max(0.0, m.pixels - (m.maxScrollExtent - _reserve));
    _reserve = utile < m.viewportDimension / 2 ? utile : 0;
  }

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _ajout.dispose();
    _defilement.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final brute = prefs.getString(AppScope.of(context).cle('courses-attente'));
    setState(() {
      _enAttente = brute == null ? [] : List<Json>.from(jsonDecode(brute) as List);
      _vue = prefs.getString('courses-vue') ?? 'rayon';
    });
    unawaited(_synchroniser());
  }

  Future<void> _choisirVue(String vue) async {
    setState(() {
      _vue = vue;
      _reserve = 0;
    });
    (await SharedPreferences.getInstance()).setString('courses-vue', vue);
  }

  Future<void> _sauverAttente() async {
    final cle = AppScope.of(context).cle('courses-attente');
    await (await SharedPreferences.getInstance()).setString(cle, jsonEncode(_enAttente));
  }

  // Rejoue les coches en attente dès qu'une requête aboutit, dans l'ordre, une à la fois.
  Future<void> _synchroniser() async {
    while (_enAttente.isNotEmpty) {
      if (!mounted) return;
      final s = AppScope.of(context);
      final op = _enAttente.first;
      try {
        final reponse = await s.api.put('/semaines/${op['semaine']}/courses/${op['nom']}', op['body'] as Json) as Json;
        if (!mounted) return;
        s.setWeek(mergerCoche(s.semaineDe(op['semaine'] as String)!, reponse));
        setState(() {
          _enAttente.removeAt(0);
          _horsLigne = false;
        });
        await _sauverAttente();
      } on Exception catch (e) {
        if (e is! ApiError) s.signalerHorsLigne();
        if (mounted) setState(() => _horsLigne = true);
        return; // toujours hors ligne : on réessaiera au prochain chargement ou tirage
      }
    }
  }

  // Coche optimiste : affichée tout de suite, envoyée dans la foulée, gardée en file si le réseau manque.
  Future<void> _cocher(AppState s, String nom, Json body) async {
    setState(() => _enAttente = [
      ..._enAttente.where((o) => o['nom'] != nom),
      {'semaine': s.semaineCourses, 'nom': nom, 'body': body},
    ]);
    await _sauverAttente();
    await _synchroniser();
  }

  // la date lue sur l'emballage, gardée avec la coche ; trop courte, une alerte le dit tout de suite
  Future<void> _noterPeremption(AppState s, Json c, String? actuelle) async {
    final p = await saisirPeremption(context, actuelle: actuelle);
    if (p == null || !mounted) return;
    if (peremptionCourte(p, c)) ScaffoldMessenger.of(context).showSnackBar(snack(context.t.couPeremptionCourte(dateCourte(p), dateCourte(c['limite_peremption'] as String)), dessus: 88));
    await _cocher(s, c['nom'] as String, {'coche': true, 'achat': achatDe(c), 'peremption': p});
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final rapport = s.listeCourses?['rapport'] as Json?;
    final theme = Theme.of(context);
    final t = context.t;

    if (s.listeCourses == null && !s.loading) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: EmptyCard(t.couChargementImpossible, pose: Pose.oups),
      );
    }
    if (rapport == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: EmptyCard(t.couPasDeListe),
      );
    }

    final courses = List<Json>.from(rapport['courses'] ?? const []);
    final placard = List<Json>.from(rapport['placard'] ?? const []);
    final ajouts = List<Json>.from(s.listeCourses?['ajouts'] ?? const []);
    final cocheesServeur = {for (final c in List<Json>.from(s.listeCourses?['cochees'] ?? const [])) c['nom'] as String: c};
    final enAttenteParNom = {for (final o in _enAttente) if (o['semaine'] == s.semaineCourses) o['nom'] as String: o['body'] as Json};

    ({bool coche, String? par, bool horsLigne, String? diff}) etat(String nom, String achat) {
      final local = enAttenteParNom[nom];
      if (local != null) return (coche: local['coche'] == true, par: s.me?['membre']?['nom'] as String?, horsLigne: _horsLigne, diff: null);
      final serveur = cocheesServeur[nom];
      if (serveur == null) return (coche: false, par: null, horsLigne: false, diff: null);
      // a_jour: false — l'achat a changé depuis le cochage, calculé par le serveur
      if (serveur['a_jour'] == false) return (coche: false, par: null, horsLigne: false, diff: diffAchat(achat, serveur['achat'] as String));
      return (coche: true, par: serveur['par'] as String?, horsLigne: false, diff: null);
    }

    bool acheterPlacard(Json p) {
      final local = enAttenteParNom[p['nom']];
      // une coche en attente sans « acheter » ne touche pas au placard
      if (local != null && local.containsKey('acheter')) return local['acheter'] == true;
      return p['acheter'] == true;
    }

    // un article de placard « à acheter » devient une ligne cochable normale, mêlée aux courses ; la carte Placard ne garde que ce qu'on a déjà
    final placardAAcheter = placard.where(acheterPlacard).map((p) => {...p, 'placard': true}).toList();
    final placardChezNous = placard.where((p) => !acheterPlacard(p)).toList();
    final articles = [...courses, ...placardAAcheter];

    final restants = articles.where((c) => !etat(c['nom'] as String, achatDe(c)).coche).toList();
    // ce qui ne tiendrait pas des courses au jour où il est cuisiné attend à part
    final plusTard = restants.where((c) => !seGarde(c)).toList();
    String? peremption(String nom) => enAttenteParNom[nom]?['peremption'] as String? ?? cocheesServeur[nom]?['peremption'] as String?;
    final parRecette = _vue == 'recette';
    final ajoutsRestants = ajouts.where((a) => a['coche'] != true).toList();
    final ajoutsCoches = ajouts.where((a) => a['coche'] == true).toList();
    // sans rayon, un ajout reste dans le bloc à part ; avec un rayon, il est dans son groupe
    bool sansRayon(Json a) => parRecette || a['rayon'] == null;

    num cout(Json item) => (item['cout'] as num?) ?? 0;
    // ce qui reste à acheter, recalculé ici pour suivre chaque coche (optimiste ou hors ligne)
    final total = restants.fold<num>(0, (sum, c) => sum + cout(c));
    // seule source de vérité pour le décompte, partagée avec le badge de l'onglet Courses (articlesRestants)
    final (panier: nbPanier, restant: nbRestants) = comptageArticles(articles, (c) => etat(c['nom'] as String, achatDe(c)).coche, ajouts);
    final nbTotal = nbPanier + nbRestants;

    // un article qui vient d'être coché reste affiché le temps de se replier
    final groupes = grouper(articles, (c) => seGarde(c) && (_partants.contains(c['nom']) || !etat(c['nom'] as String, achatDe(c)).coche), parRecette: parRecette, rayons: s.referentiel.rayons, ajouts: ajoutsRestants);
    final groupesPanier = grouper(articles, (c) => etat(c['nom'] as String, achatDe(c)).coche, parRecette: parRecette, rayons: s.referentiel.rayons, ajouts: ajoutsCoches);
    // un produit emballé peut contenir des traces des allergies du foyer : elles se disent une fois en haut, chaque produit porte une mention courte
    final allergies = {for (final a in [...courses, ...placard]) ...List<String>.from(a['verifier'] ?? const [])}.map(s.referentiel.allergene).toList();
    Widget? verifier(Json article) =>
        (article['verifier'] as List? ?? const []).isEmpty ? null : Alerte(t.couEtiquette, icone: LucideIcons.triangleAlert, precaution: true);

    Widget ligneCourse(Json c, {String? quantite, VoidCallback? onCocher}) {
      if (c['ajout'] == true) {
        final fait = c['coche'] == true;
        return LigneAjout(c, coche: fait, onCocher: () => cocherAjout(context, s, c['id'] as String, !fait), onSupprimer: fait ? null : () => supprimerAjout(context, s, c));
      }
      final e = etat(c['nom'] as String, achatDe(c));
      final estPlacard = c['placard'] == true;
      return LigneCourse(
        c: c,
        coche: e.coche,
        cout: cout(c),
        quantite: quantite,
        par: e.par != s.me?['membre']?['nom'] ? e.par : null,
        diff: e.diff,
        horsLigne: e.horsLigne,
        onReessayer: _synchroniser,
        placard: estPlacard,
        onRepasser: estPlacard ? () => _cocher(s, c['nom'] as String, {'coche': false, 'acheter': false}) : null,
        pied: !e.coche && !seGarde(c) ? Text(quandAcheter(c), style: TextStyle(color: theme.colorScheme.tertiary)) : null,
        dessous: e.coche && perissable(c) ? PeremptionLigne(c: c, peremption: peremption(c['nom'] as String), onNoter: () => _noterPeremption(s, c, peremption(c['nom'] as String))) : null,
        onChanged: (v) {
          if (v && !e.coche) onCocher?.call();
          _cocher(s, c['nom'] as String, {'coche': v, 'achat': achatDe(c)});
          if (v && perissable(c)) {
            ScaffoldMessenger.of(context)
              ..clearSnackBars()
              ..showSnackBar(snack(t.couDansLePanierDate(c['nom'] as String), action: SnackBarAction(label: t.couNoter, onPressed: () => _noterPeremption(s, c, null)), dessus: 88));
          }
        },
      );
    }

    // une section (rayon ou recette) : repliée dès que tous ses articles sont partis
    Widget groupeSection(String cleGroupe, String titre, Groupe items) => GroupeCourses(
      repliKey: _cles.putIfAbsent(cleGroupe, GlobalKey.new),
      titre: titre,
      replie: items.every((it) => it.c['ajout'] != true && _partants.contains(it.c['nom'])),
      items: [
        for (final it in items)
          (
            key: _cles.putIfAbsent('$cleGroupe:${it.c['ajout'] == true ? it.c['id'] : it.c['nom']}', GlobalKey.new),
            replie: it.c['ajout'] != true && _partants.contains(it.c['nom']),
            child: ligneCourse(
              it.c,
              quantite: it.quantite,
              onCocher: () {
                final seul = items.where((x) => !_partants.contains(x.c['nom'])).length == 1;
                _replier(it.c['nom'] as String, seul ? cleGroupe : '$cleGroupe:${it.c['nom']}');
              },
            ),
          ),
      ],
    );

    return Column(
      children: [
        // en-tête fixe : le compteur reste visible pendant qu'on fait défiler la liste
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ChoixListe(),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      nbRestants == 0 ? t.couToutAchete : t.couArticlesAAcheter(nbRestants, euros(total)),
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: t.couPartager,
                    icon: const Icon(LucideIcons.share2),
                    onPressed: () => s.partager([listeAPartager(restants.where(seGarde).toList(), const [], ajoutsRestants), plusTardAPartager(plusTard)].where((x) => x.isNotEmpty).join('\n\n')),
                  ),
                ],
              ),
              // tout acheté : la dépense est la suite ; à droite, 12 dp comme les segments et la barre : l'IconButton du dessus a sa propre marge
              if (nbRestants == 0) ...[const SizedBox(height: 8), Padding(padding: const EdgeInsets.only(right: 12), child: CarteDepense(s.listeCourses!))],
              const SizedBox(height: 8),
              // la vue choisie est mémorisée (SharedPreferences) ; cocher un article dans l'une le coche dans l'autre, même état serveur
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'rayon', label: Semantics(identifier: 'vue-rayon', child: Text(t.couParRayon))),
                    ButtonSegment(value: 'recette', label: Semantics(identifier: 'vue-recette', child: Text(t.couParRecette))),
                  ],
                  selected: {_vue},
                  onSelectionChanged: (v) => _choisirVue(v.first),
                ),
              ),
              const SizedBox(height: 8),
              // le compte écrit à côté : la barre safran ne porte pas seule l'information
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Row(
                  children: [
                    Expanded(child: LinearProgressIndicator(value: nbTotal == 0 ? 1 : 1 - nbRestants / nbTotal, semanticsLabel: t.couCoursesFaites)),
                    const SizedBox(width: 12),
                    Text(t.couPanierSur(nbPanier, nbTotal), style: theme.textTheme.labelLarge),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              await s.refresh();
              await _synchroniser();
            },
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: (n) => _ajusterReserve(n.metrics),
              child: ListView(
              controller: _defilement,
              // 8 en haut : le libellé flottant du champ d'ajout monte au-dessus de sa boîte et serait rogné par la liste
              padding: sousLaBarre(context, const EdgeInsets.fromLTRB(16, 8, 16, 16)),
              children: [
                DateCourses(s.listeCourses!),
                ChampAjout(controller: _ajout, onAjouter: () => ajouterAjout(context, s, _ajout)),
                // la dépense notée avant la fin des courses défile avec la liste : l'en-tête fixe reste court, une main au magasin
                if (nbRestants > 0 && s.listeCourses!['depense_reelle'] != null) Padding(padding: const EdgeInsets.only(top: 8), child: CarteDepense(s.listeCourses!)),
                for (final a in ajoutsRestants.where(sansRayon)) LigneAjout(a, coche: false, onCocher: () => cocherAjout(context, s, a['id'] as String, true), onSupprimer: () => supprimerAjout(context, s, a)),
                if (allergies.isNotEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Alerte(t.couAllergies(allergies.join(', ')), icone: LucideIcons.triangleAlert, precaution: true),
                    ),
                  ),
                // on regarde le placard avant de partir ; un article déjà marqué « à acheter » est une ligne cochable plus bas, pas ici
                if (placardChezNous.isNotEmpty)
                  PlacardCard(
                    placard: placardChezNous,
                    acheter: acheterPlacard,
                    verifier: verifier,
                    cout: cout,
                    onChanged: (p, v) => _cocher(s, p['nom'] as String, {'coche': false, 'acheter': v}),
                  ),
                for (final entry in groupes.entries) groupeSection('${parRecette ? 'recette' : 'rayon'}:${entry.key}', entry.key, entry.value),
                if (plusTard.any((c) => !cuiteAvant(c))) PlusTardCard(articles: plusTard.where((c) => !cuiteAvant(c)).toList(), ligne: ligneCourse),
                if (plusTard.any(cuiteAvant)) PlusTardCard(articles: plusTard.where(cuiteAvant).toList(), ligne: ligneCourse, avant: true),
                if (nbPanier > 0)
                  PanierCard(
                    nbPanier: nbPanier,
                    groupes: groupesPanier,
                    cle: (k) => _cles.putIfAbsent(k, GlobalKey.new),
                    ajoutsCoches: ajoutsCoches.where(sansRayon).toList(),
                    ligneCourse: ligneCourse,
                    onDecocherAjout: (a) => cocherAjout(context, s, a['id'] as String, false),
                  ),
                SizedBox(height: _reserve),
              ],
            ),
            ),
          ),
        ),
      ],
    );
  }
}
