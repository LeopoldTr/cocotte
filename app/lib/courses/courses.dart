import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/bandeaux.dart';
import '../core/ecran_vide.dart';
import '../core/pictos.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../l10n/l10n.dart';
import 'achats.dart';
import 'ajouts.dart';
import 'article.dart';
import 'coches.dart';
import 'conservation.dart';
import 'depense.dart';
import 'entete.dart';
import 'placard.dart';
import 'rayon.dart';
import 'repli.dart';

class CoursesPage extends StatefulWidget {
  const CoursesPage({super.key, this.onChoisir, this.affichee = true});

  // sans liste, l'écran mène au choix des plats
  final VoidCallback? onChoisir;
  // l'onglet est à l'écran
  final bool affichee;

  @override
  State<CoursesPage> createState() => _CoursesPageState();
}

class _CoursesPageState extends State<CoursesPage> with Coches {
  // cochés en train de se replier dans leur rayon ; la réserve en bas garde la hauteur retirée, sinon une liste défilée jusqu'en bas se recale et tout saute
  final _partants = <String>{};
  final _cles = <String, GlobalKey>{};
  // les rayons dont on regarde ce qui est déjà pris
  final _ouverts = <String>{};
  double _reserve = 0;
  // cochés et déjà repliés : un envoi qui échoue ensuite ne les fait pas revenir
  final _replies = <String>{};
  // celle de chaque ligne avant d'être cochée
  final _hauteurs = <String, double>{};
  // sa place reste en bas de la liste après le retour du réseau, sinon une liste défilée jusqu'en bas se recale
  bool _bandeau = false;
  final _defilement = ScrollController();
  // vue mémorisée : « rayon » (par défaut) ou « recette »
  String _vue = 'rayon';

  GlobalKey _cle(String k) => _cles.putIfAbsent(k, GlobalKey.new);

  // l'article qu'on vient d'ajouter, tant que la liste ne l'a pas encore affiché
  String? _ajoute;

  // Rangé dans son rayon ou tout en bas : la liste défile jusqu'à lui. On l'ajoute depuis le haut, il est toujours plus bas.
  Future<void> _montrer(String id) async {
    BuildContext? ligne() => [for (final e in _cles.entries) if (e.key.endsWith(':ajout-$id')) ?e.value.currentContext].firstOrNull;
    // les bandes hors de l'écran ne sont pas encore construites
    while (mounted && ligne() == null && _defilement.hasClients && _defilement.position.extentAfter > 0) {
      final p = _defilement.position;
      await _defilement.animateTo(min(p.maxScrollExtent, p.pixels + p.viewportDimension * .8), duration: const Duration(milliseconds: 120), curve: Curves.linear);
    }
    if (ligne() case final c? when c.mounted) await Scrollable.ensureVisible(c, alignment: .5, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
  }

  void _replier(String nom, String cle) {
    final hauteur = _cles[cle]?.currentContext?.size?.height ?? 0;
    setState(() {
      _partants.add(nom);
      _reserve += hauteur;
    });
    Future.delayed(repliDuree, () {
      if (!mounted) return;
      if (_partants.remove(nom)) setState(() => _replies.add(nom));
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
  void echouee(String nom) {
    if (_replies.contains(nom)) return;
    _partants.remove(nom);
    super.echouee(nom);
  }

  // on ne regarde plus la liste, ou on la recharge : ce qui attendait sur place peut partir
  void _ranger() {
    enPlace.clear();
    _bandeau = false;
  }

  Future<void> _envoyerCeQuiAttend() async {
    await synchroniser();
    if (mounted) await AppScope.of(context).envoyerTout();
  }

  // le réseau revient sans prévenir : ce qui attend repart tout seul, quel que soit l'onglet
  late final Timer _relance = Timer.periodic(const Duration(seconds: 15), (_) => unawaited(_envoyerCeQuiAttend()));

  // ce qui attend part d'abord ; sans rien en attente, ou lancée sans réseau, on relit la liste et le catalogue
  Future<void> _reessayer() async {
    final s = AppScope.of(context);
    await _envoyerCeQuiAttend();
    if (mounted && !horsLigne && s.envois.isEmpty && (s.horsLigne != null || s.catalogue.isEmpty)) await s.refresh();
  }

  @override
  void didUpdateWidget(covariant CoursesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.affichee && !widget.affichee) _ranger();
  }

  @override
  void initState() {
    super.initState();
    _relance;
    _charger();
  }

  @override
  void dispose() {
    _relance.cancel();
    _defilement.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _vue = prefs.getString('courses-vue') ?? 'rayon');
    await chargerAttente(prefs);
  }

  Future<void> _choisirVue(String vue) async {
    setState(() {
      _vue = vue;
      _ranger();
      _reserve = 0;
    });
    await (await SharedPreferences.getInstance()).setString('courses-vue', vue);
  }

  // la date lue sur l'emballage, gardée avec la coche ; trop courte, une alerte le dit tout de suite
  Future<void> _noterPeremption(AppState s, Json c, String? actuelle) async {
    final p = await saisirPeremption(context, actuelle: actuelle);
    if (p == null || !mounted) return;
    if (peremptionCourte(p, c)) ScaffoldMessenger.of(context).showSnackBar(snack(context.t.couPeremptionCourte(dateCourte(p), dateCourte(c['limite_peremption'] as String)), dessus: 16));
    // déjà rangé avec ce qui est pris : sans réseau, noter sa date ne l'en sort pas
    if (!enPlace.contains(c['nom'])) _replies.add(c['nom'] as String);
    await cocher(s, c['nom'] as String, {'coche': true, 'achat': achatDe(c), 'peremption': p});
  }

  void _toucher(AppState s, Json c, bool coche, double hauteur, VoidCallback? onCocher) {
    _replies.remove(c['nom']);
    if (!coche) _hauteurs[c['nom'] as String] = hauteur;
    if (!coche && s.horsLigne != null) enPlace.add(c['nom'] as String);
    // « à acheter plus tard » : passé tout de suite avec ce qui est pris, sans se replier
    if (!coche && s.horsLigne == null && !seGarde(c)) _replies.add(c['nom'] as String);
    if (!coche) onCocher?.call();
    cocher(s, c['nom'] as String, {'coche': !coche, 'achat': achatDe(c)});
    if (coche || !perissable(c)) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(snack(context.t.couDansLePanierDate(c['nom'] as String), action: SnackBarAction(label: context.t.couNoter, onPressed: () => _noterPeremption(s, c, null)), dessus: 16));
  }

  @override
  Widget build(BuildContext context) {
    final horsLe = AppScope.of(context).horsLigne;
    final hors = horsLe != null;
    if (AppScope.of(context).listeCourses?['rapport'] == null) {
      return Column(children: [if (horsLe != null) BandeauHorsLigne(horsLe), Expanded(child: _liste(context))]);
    }
    if (hors) _bandeau = true;
    // posé sur le bas de la liste, qui lui garde sa place : ni son arrivée ni son départ ne la déplacent
    return Stack(
      children: [
        Positioned.fill(child: _liste(context)),
        if (hors) Positioned(left: 0, right: 0, bottom: MediaQuery.paddingOf(context).bottom, child: BandeauCoursesHorsLigne(onReessayer: _reessayer)),
      ],
    );
  }

  Widget _liste(BuildContext context) {
    final s = AppScope.of(context);
    final t = context.t;
    final rapport = s.listeCourses?['rapport'] as Json?;
    if (s.listeCourses == null && !s.loading) {
      return EcranVide(titre: t.couErreurTitre, texte: t.couChargementImpossible, fond: Teinte.ciel, email: Email.framboise, action: FilledButton(onPressed: s.refresh, child: Text(t.semReessayer)));
    }
    if (rapport == null) {
      return EcranVide(
        titre: t.couVideTitre,
        texte: t.couPasDeListe,
        contenu: const FractionallySizedBox(widthFactor: .66, child: FittedBox(child: PictoImage(Picto.courses, taille: 160))),
        action: widget.onChoisir == null ? null : Semantics(identifier: 'courses-choisir', child: FilledButton(onPressed: widget.onChoisir, child: Text(t.couChoisirPlats, textAlign: TextAlign.center))),
      );
    }

    final liste = ListeCourses(week: s.listeCourses!, enAttente: s.cochesDe(s.semaineCourses), horsLigne: horsLigne, moi: s.me?['membre']?['nom'] as String?);
    // son rayon vient de la réponse du serveur : sans elle, il attend en bas et n'en bouge plus
    if (_ajoute case final id? when liste.ajouts.any((a) => a['id'] == id) && !s.envois.any((o) => o['id'] == id && o['retarde'] != true)) {
      _ajoute = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_montrer(id)));
    }
    final parRecette = _vue == 'recette';
    final articles = liste.articles;
    final restants = articles.where((c) => !liste.etat(c).coche).toList();
    // ce qui ne tiendrait pas des courses au jour où il est cuisiné attend à part
    final plusTard = restants.where((c) => !seGarde(c)).toList();
    // coché sans réseau, il y reste aussi, barré
    final enAttente = articles.where((c) => !seGarde(c) && (!liste.etat(c).coche || enPlace.contains(c['nom']))).toList();
    // seule source de vérité pour le décompte, partagée avec le nombre de l'onglet Courses (articlesRestants)
    final (:panier, :restant) = comptageArticles(articles, (c) => liste.etat(c).coche, liste.ajouts);
    // un article qui vient d'être coché reste affiché le temps de se replier ; coché sans réseau, il reste, barré, jusqu'à son envoi
    bool affiche(Json c) => seGarde(c) && (_partants.contains(c['nom']) || !liste.etat(c).coche || enPlace.contains(c['nom']));
    Map<String, Groupe> groupes(bool Function(Json) garde, bool coches) =>
        grouper(articles, garde, parRecette: parRecette, rayons: s.referentiel.rayons, ajouts: [for (final a in liste.ajouts) if ((a['coche'] == true) == coches) a], sansRayon: t.couSansRayon);
    final aPrendre = groupes(affiche, false);
    final pris = groupes((c) => liste.etat(c).coche && !enPlace.contains(c['nom']) && !_partants.contains(c['nom']), true);
    final titres = ordreDesGroupes(aPrendre.keys, pris.keys, grouper(articles, (_) => true, parRecette: parRecette, rayons: s.referentiel.rayons, ajouts: liste.ajouts, sansRayon: t.couSansRayon).keys);
    final allergies = {for (final a in [...articles, ...liste.placardChezNous]) ...List<String>.from(a['verifier'] ?? const [])};

    Widget ligne(({Json c, String? quantite}) it, {VoidCallback? onCocher}) {
      final c = it.c;
      if (c['ajout'] == true) return LigneAjout(c, onCocher: () => cocherAjout(context, s, c['id'] as String, c['coche'] != true), onSupprimer: () => supprimerAjout(context, s, c));
      final e = liste.etat(c);
      return LigneCourse(
        c,
        etat: e,
        quantite: it.quantite,
        moi: s.me?['membre']?['nom'] as String?,
        onTap: (hauteur) => _toucher(s, c, e.coche, hauteur, onCocher),
        hauteur: enPlace.contains(c['nom']) ? _hauteurs[c['nom']] ?? 0 : null,
        onRepasser: () => cocher(s, c['nom'] as String, {'coche': false, 'acheter': false}),
        onNoter: () => _noterPeremption(s, c, e.peremption),
      );
    }

    String cleDe(Json c) => c['ajout'] == true ? 'ajout-${c['id']}' : c['nom'] as String;
    Widget bande(int i, String titre) {
      final g = '${parRecette ? 'recette' : 'rayon'}:$titre';
      final deja = pris[titre] ?? const [];
      return BandeRayon(
        key: ValueKey(g),
        titre: titre,
        nom: parRecette ? null : s.referentiel.rayon(titre),
        teinte: _teintes[i % _teintes.length],
        lignes: [
          for (final it in aPrendre[titre] ?? const <({Json c, String? quantite})>[])
            (cle: _cle('$g:${cleDe(it.c)}'), replie: _partants.contains(it.c['nom']), child: ligne(it, onCocher: s.horsLigne != null ? null : () => _replier(it.c['nom'] as String, '$g:${cleDe(it.c)}'))),
        ],
        pris: [for (final it in deja) (cle: ValueKey('pris:$g:${cleDe(it.c)}'), replie: false, child: ligne(it))],
        nomsPris: [for (final it in deja) it.c['nom'] as String],
        ouvert: _ouverts.contains(g) && deja.isNotEmpty,
        onOuvrir: () => setState(() => _ouverts.contains(g) ? _ouverts.remove(g) : _ouverts.add(g)),
      );
    }

    Widget attente(String id, String titre, String aide, List<Json> xs, Teinte teinte) => BandeRayon(
      titre: titre,
      identifiant: id,
      aide: aide,
      teinte: teinte,
      lignes: [for (final c in xs) (cle: ValueKey('$id:${c['nom']}'), replie: false, child: ligne((c: c, quantite: null)))],
      pris: const [],
      nomsPris: const [],
      ouvert: false,
      onOuvrir: () {},
    );
    final avant = enAttente.where(cuiteAvant).toList(), apres = enAttente.where((c) => !cuiteAvant(c)).toList();

    return RefreshIndicator(
      onRefresh: () async {
        await s.refresh();
        await _envoyerCeQuiAttend();
        if (mounted && s.horsLigne == null) setState(_ranger);
      },
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) => _ajusterReserve(n.metrics),
        child: ListView(
          controller: _defilement,
          padding: sousLaBarre(context, EdgeInsets.zero),
          children: [
            EnteteCourses(
              restants: restant,
              panier: panier,
              total: restants.fold<num>(0, (somme, c) => somme + ((c['cout'] as num?) ?? 0)),
              vue: _vue,
              onVue: _choisirVue,
              onAjouter: () => ajouterAjout(context, s, montrer: (id) => _ajoute = id),
              onPartager: () => s.partager([listeAPartager(restants.where(seGarde).toList(), const [], [for (final a in liste.ajouts) if (a['coche'] != true) a], rayon: s.referentiel.rayon), plusTardAPartager(plusTard)].where((x) => x.isNotEmpty).join('\n\n')),
            ),
            // tout acheté : la dépense est la suite ; déjà notée, elle se relit ici
            if (restant == 0 || s.listeCourses!['depense_reelle'] != null) CarteDepense(s.listeCourses!),
            if (allergies.isNotEmpty) BandeAllergies(allergies),
            // on regarde le placard avant de partir ; un article qui manque devient une ligne de la liste
            if (liste.placardChezNous.isNotEmpty) BandePlacard(placard: liste.placardChezNous, onManque: (p) => cocher(s, p['nom'] as String, {'coche': false, 'acheter': true})),
            for (final (i, titre) in titres.indexed) bande(i, titre),
            DateCourses(s.listeCourses!),
            if (apres.isNotEmpty) attente('plus-tard', t.couPlusTard, t.couPlusTardTexte, apres, Teinte.ciel),
            if (avant.isNotEmpty) attente('avant-courses', t.couAvantCourses, t.couAvantCoursesTexte, avant, Teinte.lavande),
            SizedBox(height: _reserve),
            if (_bandeau) Visibility(visible: false, maintainSize: true, maintainAnimation: true, maintainState: true, child: BandeauCoursesHorsLigne(onReessayer: _reessayer)),
          ],
        ),
      ),
    );
  }

  // les bandes se suivent sans jamais répéter leur voisine ; les légumes d'abord, sur le vert
  static const _teintes = [Teinte.pois, Teinte.radis, Teinte.lavande, Teinte.menthe, Teinte.ciel];
}
