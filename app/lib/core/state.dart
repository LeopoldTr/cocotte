import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';
import 'agenda.dart';
import 'api.dart';
import 'cache.dart';
import 'espaces.dart';
import 'rappels.dart';
import 'referentiel.dart';
import 'ui.dart';
import 'weeks.dart';

export 'agenda.dart';
export 'espaces.dart';
export 'referentiel.dart';

part 'avis.dart';
part 'edition_foyer.dart';
part 'minuteurs_state.dart';

const _garderJour = Object();

class AppState extends ChangeNotifier with _EditionFoyer, _Avis, _Minuteurs {
  AppState(this.api, {required this.espace, required this.onLogout, this.selecteur, this.rappels, this.partager = partagerTexte, this.onEvenement, DateTime? today})
    : _today = today,
      semaine = targetWeek(today ?? DateTime.now());

  @override
  final Api api;
  // l'identifiant local du foyer affiché : ses données enregistrées sur le téléphone en portent le préfixe
  final String espace;
  // les autres foyers de ce téléphone ; absent, pas de sélecteur
  final Selecteur? selecteur;
  final VoidCallback onLogout;
  @override
  final Rappels? rappels;
  final Future<void> Function(String texte) partager;
  // le plus récent des événements des autres membres depuis le dernier passage
  final void Function(Json evenement)? onEvenement;
  final DateTime? _today;
  // vient de rejoindre le foyer : son profil passe avant les menus
  bool bienvenue = false;
  @override
  String semaine;
  // sans réseau, on affiche les données enregistrées à cette date
  DateTime? horsLigne;
  @override
  Json? me;
  @override
  Json? week;
  // la semaine précédente, pour noter ses plats
  Json? semainePassee;
  // la semaine d'après, qu'on peut préparer quand on veut ; validée, elle peut prendre le relais avant le vendredi
  Json? suivante;
  // la semaine affichée par ‹ › quand elle diffère de l'active (semaine) : lecture seule, sauf la suivante
  String? _vue;
  Json? semaineVue;
  bool chargementVue = false;

  String cle(String cle) => '$espace/$cle';

  String get affichee => _vue ?? semaine;

  String get prochaine => shiftWeek(semaine, 1);

  // Semaine se modifie sur l'active et la suivante ; les autres se lisent seules
  bool get modifiable => affichee == semaine || affichee == prochaine;

  // la semaine que remplissent Semaine et Recettes : celle affichée, si on peut la modifier
  String get cible => modifiable ? affichee : semaine;

  Json? semaineDe(String id) => [week, suivante, semainePassee, semaineVue].where((w) => w?['semaine'] == id).firstOrNull;

  // Courses montre l'active, ou la suivante une fois les deux validées
  String? _courses;

  bool get deuxListes => week?['menu'] != null && suivante?['menu'] != null;

  String get semaineCourses => deuxListes && _courses == prochaine ? prochaine : semaine;

  Json? get listeCourses => semaineDe(semaineCourses);

  void voirCourses(String id) {
    _courses = id;
    notifyListeners();
  }
  // une proposition automatique par semaine et par lancement : l'utilisateur relance lui-même ensuite
  final Set<String> proposees = {};
  @override
  List<Json> recettes = [];
  List<Json> catalogue = [];
  Map<String, String> icones = {};
  Map<String, Json> articles = {};
  Referentiel referentiel = Referentiel.vide;
  bool _referentielFrais = false;
  bool loading = true;

  Json get reglages => (me?['foyer']?['reglages'] as Json?) ?? const {};

  // 1 lundi … 7 dimanche ; le plan commence le lendemain
  int get jourSession => (reglages['jour_session'] as num? ?? 7).toInt();

  @override
  List<Json> get membres => List<Json>.from(me?['membres'] ?? const []);

  @override
  Json? membre(String id) => membres.where((m) => m['id'] == id).firstOrNull;

  String get invitation => traduction.invitationPartage(
    '${api.base}/web/?code=${me!['foyer']['code']}',
    surPlay ? 'https://play.google.com/store/apps/details?id=dev.tripot.batch_cooking' : '${api.base}/app/batch-cooking.apk',
    '${me!['foyer']['code']}',
  );

  DateTime get maintenant => _today ?? DateTime.now();

  // ce qu'attrape chaque terme « ne mange pas » ou « préfère éviter » ; un échec se retente au prochain affichage
  final Map<String, Future<List<String>>> _correspondances = {};

  Future<List<String>> correspondances(String terme) => _correspondances[terme] ??= api
      .get('/catalogue/correspondances?terme=${Uri.encodeQueryComponent(terme)}')
      .then(
        (r) => List<String>.from((r as Json)['articles']),
        onError: (Object e) {
          _correspondances.remove(terme);
          throw e;
        },
      );

  // Le catalogue grandit quand une recette apporte un nouvel ingrédient : à recharger après chaque enregistrement.
  Future<void> loadCatalogue() async {
    _correspondances.clear();
    catalogue = List<Json>.from(await api.get('/catalogue') as List);
    articles = {for (final c in catalogue) c['nom'] as String: c};
    icones = {
      for (final c in catalogue)
        if (c['icone'] != null)
          for (final n in [c['nom'], ...List<String>.from(c['alias'])]) n as String: c['icone'] as String,
    };
    notifyListeners();
  }

  Future<void> refresh() async {
    if (api.jeton == null) return;
    semaine = targetWeek(maintenant, depart: departDe(jourSession));
    rappelsCoupes = (await SharedPreferences.getInstance()).getBool('rappels-coupes') ?? false;
    loading = true;

    notifyListeners();
    try {
      await guard(() async {
        await Future.wait([
          _moi().then((m) => me = m),
          api.get('/recettes').then((r) => recettes = List<Json>.from(r as List)),
          if (catalogue.isEmpty) loadCatalogue(),
          if (!_referentielFrais) chargerReferentiel(api).then((r) => (referentiel = r.$1, _referentielFrais = r.$2)),
        ]);
        semaine = targetWeek(maintenant, depart: departDe(jourSession));
        await _loadTrois();
        // le plan visé a déjà commencé et sa session est passée : sans menu (foyer tout neuf, semaine oubliée),
        // le planifier n'a plus de sens, on prépare le suivant ; « ‹ » ramène sur celui en cours
        if (week case final w? when w['menu'] == null && !maintenant.isBefore(debutPlan(w))) {
          semaine = shiftWeek(semaine, 1);
          await _loadTrois();
        }
        await _avancer();
      });
      horsLigne = null;
      await _sauver(avecRecettes: true);
      await _annoncer();
    } on Exception {
      // au magasin sans réseau : la liste de courses et la semaine restent lisibles
      await _restaurer();
    }
    loading = false;
    notifyListeners();
    programmerRappels();
  }

  // Rappels coupés depuis Foyer : un réglage de ce téléphone, pas du foyer
  bool rappelsCoupes = false;

  // aussi après une dépense notée ou des réglages changés : la notification des courses suit la semaine
  void programmerRappels() {
    rappels?.programmer(rappelsCoupes ? const [] : rappelsAVenir);
    rappels?.programmerDepense(rappelsCoupes ? null : rappelDepense, semaine, dateSemaine(semaine, debutDe(semaine)));
  }

  Future<void> couperRappels(bool coupes) async {
    rappelsCoupes = coupes;
    notifyListeners();
    programmerRappels();
    await (await SharedPreferences.getInstance()).setBool('rappels-coupes', coupes);
  }

  // Le premier lancement retient seulement où en sont les nouvelles ; ensuite, ce que les autres ont fait depuis s'annonce.
  // Un champ quitté en revenant s'enregistre pendant l'actualisation : /moi se lit après les envois, et se relit si un autre part entre-temps.
  Future<Json> _moi() async {
    while (true) {
      final vues = _modifications;
      await _envois;
      if (vues != _modifications) continue;
      final moi = await api.get('/moi') as Json;
      if (vues == _modifications) return moi;
    }
  }

  Future<void> _annoncer() async {
    final evenements = [for (final e in List<Json>.from(me!['evenements'] ?? const [])) (DateTime.parse(e['cree_le']), e)];
    if (evenements.isEmpty) return;
    // un événement « reglages » regroupé garde sa place mais avance sa date : on trie par date
    evenements.sort((a, b) => b.$1.compareTo(a.$1));
    final prefs = await SharedPreferences.getInstance();
    final vu = DateTime.tryParse(prefs.getString(cle('evenement-vu')) ?? '');
    await prefs.setString(cle('evenement-vu'), evenements.first.$1.toIso8601String());
    if (vu == null) return;
    final nouveau = evenements.where((e) => e.$1.isAfter(vu) && e.$2['membre'] != me!['membre']['nom']).firstOrNull;
    if (nouveau != null) onEvenement?.call(nouveau.$2);
  }

  // le profil et les semaines changent à chaque coche ; les recettes (~1 Mo) seulement quand on les relit
  Future<void> _sauver({bool avecRecettes = false}) async {
    final prefs = await SharedPreferences.getInstance();
    if (avecRecettes) await ecrireCache(prefs, cle('cache-recettes'), recettes);
    await ecrireCache(prefs, cle('cache'), {'le': (_donneesDu = DateTime.now()).toIso8601String(), 'me': me, 'week': week, 'semainePassee': semainePassee, 'suivante': suivante});
  }

  Future<void> _restaurer() async {
    final prefs = await SharedPreferences.getInstance();
    final c = lireCache(prefs, cle('cache')) as Json?;
    final r = lireCache(prefs, cle('cache-recettes')) as List?;
    if (c == null || r == null) return;
    me = c['me'];
    recettes = List<Json>.from(r);
    // la semaine enregistrée a pu devenir la précédente (vendredi) : elle sert alors à « Aujourd'hui »
    final w = c['week'] as Json?;
    // la suivante avait pris le relais tôt : on la garde active
    if (w?['semaine'] == prochaine) semaine = prochaine;
    week = w?['semaine'] == semaine ? w : null;
    semainePassee = w?['semaine'] == shiftWeek(semaine, -1) ? w : c['semainePassee'];
    suivante = (c['suivante'] as Json?)?['semaine'] == prochaine ? c['suivante'] : null;
    horsLigne = _donneesDu = DateTime.parse(c['le']);
  }

  // relue toutes les 8 s en cuisine : c'est souvent elle qui découvre la première que le réseau manque, ou qu'il est revenu
  Future<void> loadWeek() async {
    try {
      setWeek(await api.get('/semaines/$semaine') as Json);
    } on Exception catch (e) {
      if (e is! ApiError) signalerHorsLigne();
      rethrow;
    }
    if (!loading) enLigne();
  }

  void enLigne() {
    if (horsLigne == null) return;
    horsLigne = null;
    notifyListeners();
  }

  // date des données affichées : celle du dernier chargement réussi
  DateTime? _donneesDu;

  // le premier échec réseau d'une action ou d'un chargement affiche la bannière, sans attendre un rafraîchissement raté
  void signalerHorsLigne() {
    if (horsLigne != null) return;
    horsLigne = _donneesDu ?? DateTime.now();
    notifyListeners();
  }

  Future<void> _loadSemainePassee() async => semainePassee = await api.get('/semaines/${shiftWeek(semaine, -1)}') as Json;

  Future<void> _loadSuivante() async => suivante = await api.get('/semaines/$prochaine') as Json;

  Future<void> _loadTrois() => Future.wait([loadWeek(), _loadSemainePassee(), _loadSuivante()]);

  // l'active ou la suivante, relue du serveur
  Future<void> charger(String id) async => id == semaine ? loadWeek() : setWeek(await api.get('/semaines/$id') as Json);

  // Validée alors qu'il ne reste rien à cuisiner sur l'active, la suivante devient l'active sans attendre le vendredi.
  Future<void> _avancer() async {
    if (!avanceeTot(week, suivante)) return;
    semainePassee = week;
    week = suivante;
    semaine = prochaine;
    await _loadSuivante();
  }

  // ‹ › : navigue vers une semaine passée ou la suivante sans toucher à l'active (semaine) ; GET /semaines/:s la crée au besoin
  Future<void> voir(String cible) async {
    if (cible == semaine || cible == prochaine) {
      _vue = cible == semaine ? null : cible;
      semaineVue = null;
      notifyListeners();
      if (cible == prochaine) await guard(() => charger(cible));
      return;
    }
    _vue = cible;
    chargementVue = true;
    notifyListeners();
    try {
      semaineVue = await guard(() => api.get('/semaines/$cible')) as Json?;
    } finally {
      chargementVue = false;
      notifyListeners();
    }
  }

  Future<void> semainePrecedente() => voir(shiftWeek(affichee, -1));

  Future<void> semaineSuivante() => voir(shiftWeek(affichee, 1));

  Future<void> revenir() => voir(semaine);

  // range une réponse du serveur à sa place : l'active, la suivante, la précédente ou celle affichée
  @override
  void setWeek(Json w) {
    final id = w['semaine'] as String? ?? semaine;
    if (id == semaine) {
      week = w;
      _synchroniserAlarmes(maintenant);
    } else if (id == prochaine) {
      suivante = w;
    } else if (id == semainePassee?['semaine']) {
      semainePassee = w;
    } else if (id == _vue) {
      semaineVue = w;
    }
    notifyListeners();
    if (me != null) _sauver();
  }

  // jour : le jour de la semaine (1 lundi … 7 dimanche) où la recette est cuisinée le soir, null pour la session ; absent, le serveur garde le sien
  Future<Json> choisir(String id, String recette, int portions, {Object? jour = _garderJour}) async {
    final w = await api.put('/semaines/$id/recettes/$recette', {'portions': portions, if (jour != _garderJour) 'jour': jour}) as Json;
    setWeek(w);
    return w;
  }

  // les J'aime comblent ce qui manque à la semaine, sans toucher aux plats choisis ; rend les noms ajoutés
  Future<List<String>> completer(String id) async {
    final w = await api.post('/semaines/$id/completer') as Json;
    setWeek(w);
    return List<String>.from(w['ajoutees']);
  }

  // « C'est parti » : l'accueil s'affiche une fois la semaine relue, pas celle d'avant l'arrivée
  Future<void> commencer() async {
    await refresh();
    bienvenue = false;
    notifyListeners();
  }

  // true si le serveur n'a rien eu à recalculer (sélection et foyer inchangés) ; echange {a, b} : deux repas du plan validé changent de place
  Future<bool> valider(String id, [Json? echange]) async {
    final w = await (echange == null ? api.post('/semaines/$id/plan') : api.patch('/semaines/$id/plan', echange)) as Json;
    setWeek(w);
    if (id == prochaine) await _avancer();
    notifyListeners();
    programmerRappels();
    return w['inchange'] == true;
  }

  Future<void> loadRecettes() async {
    recettes = List<Json>.from(await api.get('/recettes') as List);
    notifyListeners();
    if (me != null) await _sauver(avecRecettes: true);
  }

  Json? recette(String id) => recettes.where((r) => r['id'] == id).firstOrNull;

  Json? recetteNommee(String nom) => recettes.where((r) => r['nom'] == nom).firstOrNull;

  // Un jeton refusé ramène à l'accueil ; les autres erreurs remontent à l'écran.
  Future<T?> guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ApiError catch (e) {
      if (e.status == 401) onLogout();
      rethrow;
    }
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
