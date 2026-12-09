import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/api.dart';
import 'core/home.dart';
import 'core/rappels.dart';
import 'core/state.dart';
import 'core/theme.dart';
import 'core/ui.dart';
import 'foyer/foyer.dart';
import 'l10n/l10n.dart';
import 'onboarding/onboarding.dart';

const _storage = FlutterSecureStorage();
const _tokenKey = 'jeton';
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

class _BatchAppState extends State<BatchApp> {
  late final Api api = Api(client: widget.client);
  final _navigateur = GlobalKey<NavigatorState>();
  final _messager = GlobalKey<ScaffoldMessengerState>();
  AppState? state;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    _storage.read(key: _tokenKey).then((jeton) {
      if (jeton != null) {
        final s = state = _etat(jeton);
        s.refresh().then((_) => _signalerAutreFoyer(s));
      }
      setState(() => ready = true);
    });
  }

  // un lien d'invitation vers un autre foyer, ouvert déjà connecté : on le dit au lieu de l'ignorer
  void _signalerAutreFoyer(AppState s) {
    final code = widget.codeInvitation?.trim().toUpperCase() ?? '';
    final actuel = '${s.me?['foyer']?['code'] ?? ''}'.toUpperCase();
    if (code.isEmpty || actuel.isEmpty || code == actuel) return;
    _messager.currentState?.showSnackBar(snack(traduction.lienAutreFoyer, duration: const Duration(seconds: 8)));
  }

  AppState _etat(String jeton) {
    api.jeton = jeton;
    return AppState(
      api,
      onLogout: logout,
      rappels: widget.rappels,
      partager: widget.partager ?? partagerTexte,
      onEvenement: (e) => _messager.currentState?.showSnackBar(snack(phrase(e))),
      today: widget.today,
    );
  }

  // Le foyer est lu avant de quitter l'embarquement : il décide du premier écran (questionnaire, bienvenue ou semaine).
  Future<void> login(String jeton, {bool bienvenue = false}) async {
    await _storage.write(key: _tokenKey, value: jeton);
    final s = _etat(jeton)..bienvenue = bienvenue;
    await s.refresh();
    setState(() => state = s);
  }

  Future<void> logout() async {
    // d'abord le jeton : la session fermée ne recharge plus rien, même depuis une page qui se referme
    api.jeton = null;
    // la page Foyer ou un profil ouverts par-dessus partent avec la session
    _navigateur.currentState?.popUntil((route) => route.isFirst);
    await _storage.delete(key: _tokenKey);
    final prefs = await SharedPreferences.getInstance();
    for (final cle in ['cache', 'cache-recettes', 'evenement-vu', 'questionnaire-etape']) {
      await prefs.remove(cle);
    }
    setState(() => state = null);
  }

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
          : AppScope(state: state!, child: const Home()),
    );
  }
}
