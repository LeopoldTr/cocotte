import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'core/api.dart';
import 'core/home.dart';
import 'core/rappels.dart';
import 'core/state.dart';
import 'core/theme.dart';
import 'core/ui.dart';
import 'foyer/foyer.dart';
import 'l10n/l10n.dart';
import 'onboarding/onboarding.dart';

// la langue forcée du build de vérification (scripts/verif) ; vide : celle du téléphone
const _langueForcee = String.fromEnvironment('LOCALE');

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

  @override
  List<Espace> get espaces => List.unmodifiable(_espaces.liste);

  @override
  String? get actif => _espaces.actif;

  @override
  void initState() {
    super.initState();
    Espaces.lire().then((e) {
      _espaces = e;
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
    await s.refresh();
  }

  // Le foyer est lu avant de quitter l'embarquement : il décide du premier écran (questionnaire, bienvenue ou semaine).
  Future<void> login(Json reponse, {bool bienvenue = false}) async {
    final e = await _espaces.ajouter(reponse['jeton'] as String, reponse['foyer'] as Json);
    // abandonné dès que le nouveau est l'actif enregistré : un refus qui lui revient pendant le chargement n'oublie rien
    state?.abandonner();
    final s = _etat(e)..bienvenue = bienvenue;
    await s.refresh();
    _quitterCourant();
    setState(() => state = s);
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
    return MaterialApp(
      title: 'Cocotte',
      navigatorKey: _navigateur,
      scaffoldMessengerKey: _messager,
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeMode: ThemeMode.system,
      // la langue du téléphone ; une autre que le français ou l'anglais retombe sur le français
      locale: _langueForcee.isEmpty ? null : Locale(_langueForcee),
      supportedLocales: langues,
      localeResolutionCallback: resoudreLangue,
      builder: kIsWeb ? (context, child) => LargeurTelephone(child: child!) : null,
      localizationsDelegates: [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
      home: !ready
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : state == null
          ? Onboarding(api: api, onReady: login, code: widget.codeInvitation)
          // chaque foyer repart de zéro : onglet, coches en attente et pages ouvertes ne passent pas de l'un à l'autre
          : AppScope(state: state!, child: Home(key: ValueKey(state!.espace))),
    );
  }
}
