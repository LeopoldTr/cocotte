import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/api.dart';
import 'core/home.dart';
import 'core/langue.dart';
import 'core/rappels.dart';
import 'core/state.dart';
import 'core/theme.dart';
import 'core/ui.dart';
import 'foyer/foyer.dart';
import 'l10n/l10n.dart';
import 'onboarding/onboarding.dart';

// le navigateur n'a pas de notifications programmées : ni rappels du soir ni sonnerie de minuteur app fermée
void main() => runApp(BatchApp(rappels: kIsWeb ? null : Rappels(), codeInvitation: kIsWeb ? Uri.base.queryParameters['code'] : null));

class BatchApp extends StatefulWidget {
  const BatchApp({super.key, this.client, this.today, this.rappels, this.partager, this.codeInvitation});

  final http.Client? client;
  final Rappels? rappels;
  final DateTime? today;
  // le code du lien d'invitation ouvert dans le navigateur (…/web/?code=7TUK9D6T)
  final String? codeInvitation;
  final Future<void> Function(String texte)? partager;

  @override
  State<BatchApp> createState() => _BatchAppState();
}

class _BatchAppState extends State<BatchApp> implements Selecteur {
  // sans jeton : créer un foyer ou en rejoindre un ; chaque foyer a ensuite le sien
  late final Api api = Api(client: widget.client);
  final _navigateur = GlobalKey<NavigatorState>();
  final _messager = GlobalKey<ScaffoldMessengerState>();
  late Espaces _espaces;
  AppState? state;
  bool ready = false;
  // le foyer du prochain repas, la dernière fois qu'on l'a calculé : l'app ne change d'elle-même que lorsqu'il change
  String? _applique;
  // les séjours à venir et la maison quittée : chargés pour leurs seuls rappels
  List<AppState> _autres = const [];
  late final AppLifecycleListener _reveil;

  @override
  List<Espace> get espaces => List.unmodifiable(_espaces.liste);

  @override
  String? get actif => _espaces.actif;

  @override
  void initState() {
    super.initState();
    _reveil = AppLifecycleListener(onResume: _suivreLeMoment);
    _lireLangue().then((_) => Espaces.lire()).then((e) async {
      _espaces = e;
      _applique = _foyerDuMoment;
      if (_applique case final id? when id != e.actif) await e.activer(id);
      if (!mounted) return;
      if (e.courant case final c?) {
        final s = state = _etat(c);
        s.refresh().then((_) {
          _ouvrirLien(s);
          synchroniser();
        });
      }
      setState(() => ready = true);
    });
  }

  // avant la première requête : le serveur répond dans cette langue ; rien de choisi, le français, quelle que soit celle du téléphone
  Future<void> _lireLangue() async {
    final prefs = await SharedPreferences.getInstance();
    resoudreLangue(Locale(prefs.getString('langue') ?? 'fr'), langues);
  }

  // Un réglage de ce téléphone, pas du foyer : l'écran change tout de suite, même sans réseau, puis ce qui vient du serveur.
  bool _choisirLangue(LangueChoisie choix) {
    if (choix.code == langue) return true;
    setState(() => resoudreLangue(Locale(choix.code), langues));
    SharedPreferences.getInstance().then((prefs) => prefs.setString('langue', choix.code));
    state?.changerLangue();
    return true;
  }

  @override
  void dispose() {
    _reveil.dispose();
    super.dispose();
  }

  String? get _foyerDuMoment => foyerApplique(_espaces.liste, prochainCreneau(AppState.heure(widget.today)), _espaces.actif);

  // Le départ ou le retour est arrivé : l'app ouvre l'autre foyer, sauf si un minuteur tourne en cuisine. Entre-temps, celui qu'on a choisi reste.
  Future<void> _suivreLeMoment() async {
    if (!ready || state == null || state!.minuteurs.isNotEmpty) return;
    final avant = _applique;
    final id = _applique = _foyerDuMoment;
    if (id != null && id != avant && id != _espaces.actif) await basculer(id);
  }

  Future<void> _chargerAutres() async {
    if (widget.rappels == null) return;
    final affiche = state;
    final maintenant = AppState.heure(widget.today);
    final sejour = _espaces.courant?.sejour;
    final maison = sejour == null ? null : _espaces.liste.where((e) => e.sejour == null).firstOrNull;
    final autres = [
      for (final e in _espaces.liste)
        if (e.id != _espaces.actif && (e.id == maison?.id || (e.sejour?.ouvert(maintenant) ?? false))) AppState(Api(client: widget.client, jeton: e.jeton), espace: e.id, onLogout: () {}, today: widget.today),
    ];
    if (autres.isEmpty && _autres.isEmpty) return;
    await Future.wait([for (final s in autres) s.chargerPourRappels()]);
    if (!identical(state, affiche)) return;
    _autres = [for (final s in autres) if (s.me != null) s];
    affiche?.programmerRappels();
  }

  // un lien d'invitation ouvert déjà connecté : son foyer s'ajoute à côté du courant, ou s'affiche s'il est déjà là
  void _ouvrirLien(AppState s) {
    final code = widget.codeInvitation?.toUpperCase().replaceAll(RegExp(r'[\s-]'), '') ?? '';
    if (code.isEmpty || !mounted || state != s || code == '${s.me?['foyer']?['code'] ?? ''}'.toUpperCase()) return;
    final connu = _espaces.liste.where((e) => e.code?.toUpperCase() == code).firstOrNull;
    connu == null ? ajouter(creer: false, code: code) : basculer(connu.id);
  }

  AppState _etat(Espace e) {
    late final AppState s;
    s = AppState(
      Api(client: widget.client, jeton: e.jeton),
      espace: e.id,
      selecteur: this,
      // un foyer quitté n'a plus de jeton : ses requêtes encore en route n'oublient rien
      onLogout: () {
        if (identical(state, s) && !s.abandonne) oublier(e.id);
      },
      rappels: widget.rappels,
      partager: widget.partager ?? partagerTexte,
      onEvenement: (ev) => _messager.currentState?.showSnackBar(snack(phrase(ev))),
      autres: () => identical(state, s) ? _autres : const [],
      today: widget.today,
    );
    s.addListener(() {
      if (s.me?['foyer'] case final Json foyer) _espaces.suivre(e.id, foyer);
    });
    return s;
  }

  // l'ancien foyer ne recharge plus rien ; les pages ouvertes par-dessus partent avec lui
  void _quitterCourant() {
    state?.abandonner();
    _navigateur.currentState?.popUntil((route) => route.isFirst);
    _messager.currentState?.clearSnackBars();
  }

  Future<void> _afficher(Espace e) async {
    final s = _etat(e);
    setState(() => state = s);
    _autres = const [];
    await s.refresh();
    await _chargerAutres();
  }

  // Le foyer est lu avant de quitter l'embarquement : il décide du premier écran (questionnaire, bienvenue ou semaine).
  Future<void> login(Json reponse, {bool bienvenue = false}) async {
    final e = await _espaces.ajouter(reponse['jeton'] as String, reponse['foyer'] as Json);
    // abandonné dès que le nouveau est l'actif enregistré : un refus qui lui revient pendant le chargement n'oublie rien
    state?.abandonner();
    final s = _etat(e)..bienvenue = bienvenue;
    await s.refresh();
    if (await _relierAMaMaison(s)) await s.refresh();
    _quitterCourant();
    setState(() => state = s);
    _applique = _foyerDuMoment;
    if (s.sejour != null) await synchroniser();
  }

  // Invité à un séjour avec sa propre maison sur ce téléphone : ses deux fiches sont à lui, ses allergies et ses absences suivent.
  Future<bool> _relierAMaMaison(AppState s) async {
    final maison = _espaces.liste.where((e) => e.sejour == null && e.id != s.espace).firstOrNull;
    if (s.sejour == null || maison == null) return false;
    try {
      await s.api.post('/moi/espaces/relier', {'jeton': maison.jeton});
      return true;
    } on Exception {
      // déjà reliées, ou hors ligne : le séjour s'ouvre quand même
      return false;
    }
  }

  @override
  Future<void> prevoir(Json reponse) async {
    await _espaces.ajouter(reponse['jeton'] as String, reponse['foyer'] as Json, afficher: false);
    await state?.refresh();
  }

  @override
  Future<void> basculer(String id) async {
    if (id == _espaces.actif) return;
    _quitterCourant();
    await _espaces.activer(id);
    await _afficher(_espaces.courant!);
  }

  // un jeton refusé, une déconnexion ou un foyer quitté l'oublient aussi : le foyer suivant s'affiche, sinon l'accueil
  @override
  Future<void> oublier(String id) async {
    final courant = id == _espaces.actif;
    if (courant) _quitterCourant();
    await _espaces.oublier(id);
    if (!courant) return setState(() {});
    final suivant = _espaces.courant;
    if (suivant == null) return setState(() => state = null);
    await _afficher(suivant);
  }

  // les autres foyers de la personne, avec le jeton du foyer affiché ; hors ligne ou refusé, la liste reste celle du téléphone
  @override
  Future<void> synchroniser() async {
    final s = state;
    if (s == null || s.abandonne) return;
    try {
      if (await _espaces.synchroniser(s.api) && mounted) setState(() {});
      await _suivreLeMoment();
      if (identical(state, s)) await _chargerAutres();
    } on Exception {
      return;
    }
  }

  // un foyer créé depuis le sélecteur est rattaché à la personne du foyer affiché
  @override
  void ajouter({required bool creer, String? code}) => _navigateur.currentState?.push(
    MaterialPageRoute<void>(builder: (_) => Onboarding(api: api, creerAvec: creer ? state?.api : null, onReady: login, code: code, debut: creer ? 'creer' : 'code')),
  );

  @override
  Widget build(BuildContext context) {
    return NotificationListener<LangueChoisie>(
      onNotification: _choisirLangue,
      child: MaterialApp(
        title: 'Cocotte',
        navigatorKey: _navigateur,
        scaffoldMessengerKey: _messager,
        debugShowCheckedModeBanner: false,
        theme: theme(Brightness.light),
        darkTheme: theme(Brightness.dark),
        themeMode: ThemeMode.system,
        locale: Locale(langue),
        supportedLocales: langues,
        localeResolutionCallback: resoudreLangue,
        // les pages sans barre du haut garderaient le réglage de la page quittée
        builder: (context, child) => AnnotatedRegion(value: heure(fond: Theme.of(context).brightness), child: kIsWeb ? LargeurTelephone(child: child!) : child!),
        localizationsDelegates: [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
        home: !ready
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : state == null
            ? Onboarding(api: api, onReady: login, code: widget.codeInvitation)
            // chaque foyer repart de zéro : onglet, coches en attente et pages ouvertes ne passent pas de l'un à l'autre
            // la reprise après une fermeture par Android ne couvre que l'accueil : posée sur MaterialApp, elle lui ferait résoudre la langue avant qu'on l'ait lue
            : RootRestorationScope(restorationId: 'cocotte', child: AppScope(state: state!, child: Home(key: ValueKey(state!.espace)))),
      ),
    );
  }
}
