part of 'state.dart';

// Ce que Courses n'a pas encore pu envoyer : les coches des articles, et ce qu'on a noté soi-même (la dépense, ses propres articles).
// La file de ces dernières est gardée sur le téléphone et rejouée dans l'ordre ; l'écran les montre déjà.
mixin _Envois on ChangeNotifier {
  Api get api;
  Json? get me;
  bool get abandonne;
  String cle(String cle);
  Json? semaineDe(String id);
  void setWeek(Json w);
  void signalerHorsLigne();
  void enLigne();

  // Les coches de Courses qui attendent leur envoi, dans l'ordre : la liste et le nombre de l'onglet les comptent déjà
  List<Json> coches = const [];

  void attendre(List<Json> ops) {
    coches = ops;
    notifyListeners();
  }

  Map<String, Json> cochesDe(String semaine) => {
    for (final o in coches)
      if (o['semaine'] == semaine) o['nom'] as String: o['body'] as Json,
  };

  // { n, type: depense | ajout | cocher | retirer, semaine, … } ; retarde : un premier envoi a échoué
  List<Json> envois = const [];
  Future<void>? _lecture, _vidage;
  final _refus = <String, ApiError>{};

  Future<void> _lireEnvois() => _lecture ??= () async {
    final brute = (await SharedPreferences.getInstance()).getString(cle('envois-attente'));
    if (brute == null) return;
    envois = [for (final o in jsonDecode(brute) as List) {...o as Json, 'retarde': true}];
    notifyListeners();
  }();

  // la même modification en mémoire et sur le téléphone : un foyer rouvert entre-temps a pu allonger la file enregistrée
  Future<void> _modifierEnvois(List<Json> Function(List<Json> file) f) async {
    final prefs = await SharedPreferences.getInstance();
    envois = f(envois);
    final brute = prefs.getString(cle('envois-attente'));
    // un foyer oublié n'a plus de file à écrire
    if (!abandonne || brute != null) {
      unawaited(prefs.setString(cle('envois-attente'), jsonEncode(f(brute == null ? const [] : List<Json>.from(jsonDecode(brute) as List)))));
    }
    notifyListeners();
  }

  // vrai : le serveur l'a reçue ; faux : gardée, elle partira au retour du réseau. Une ApiError : refusée pour de bon.
  Future<bool> envoyer(Json op) async {
    await _lireEnvois();
    final n = nouvelId();
    bool remplacee(Json o) => op['type'] == 'depense' && o['type'] == 'depense' && o['semaine'] == op['semaine'];
    await _modifierEnvois((file) => [for (final o in file) if (!remplacee(o)) o, {...op, 'n': n}]);
    await envoyerTout();
    if (_refus.remove(n) case final refus?) throw refus;
    return !envois.any((o) => o['n'] == n);
  }

  // Dans l'ordre, un à la fois ; s'arrête au premier qui ne passe pas.
  Future<void> envoyerTout() async {
    await _lireEnvois();
    if (envois.isNotEmpty) await (_vidage ??= _vider());
  }

  Future<void> _vider() async {
    try {
      while (envois.isNotEmpty && !abandonne) {
        if (!await _envoyerPremier()) return;
      }
    } finally {
      _vidage = null;
    }
  }

  Future<bool> _envoyerPremier() async {
    final op = envois.first;
    try {
      final reponse = await _requete(op).timeout(const Duration(seconds: 10));
      if (semaineDe(op['semaine'] as String) case final w?) setWeek(avecEnvois(w, [op], recu: reponse as Json?));
      enLigne();
    } on Exception catch (e) {
      if (e is ApiError && e.parApi && const [400, 404, 409].contains(e.status)) {
        // déjà retiré par l'autre téléphone : c'est ce qu'on voulait ; un envoi rejoué plus tard n'a plus personne à qui le dire
        if (op['type'] == 'retirer') {
          if (semaineDe(op['semaine'] as String) case final w?) setWeek(avecEnvois(w, [op]));
        } else if (op['retarde'] != true) {
          _refus[op['n'] as String] = e;
        }
      } else {
        if (e is! ApiError || !e.parApi) signalerHorsLigne();
        await _modifierEnvois((file) => [for (final o in file) {...o, 'retarde': true}]);
        return false;
      }
    }
    await _modifierEnvois((file) => [for (final o in file) if (o['n'] != op['n']) o]);
    return true;
  }

  Future<dynamic> _requete(Json op) {
    final base = '/semaines/${op['semaine']}';
    return switch (op['type']) {
      'depense' => api.put('$base/depense', {'montant': op['montant']}),
      // l'id vient d'ici : renvoyé après une réponse perdue, l'article ne se double pas, et on le coche avant même son départ
      'ajout' => api.post('$base/courses/ajouts', {'id': op['id'], 'nom': op['nom']}),
      'cocher' => api.patch('$base/courses/ajouts/${op['id']}', {'coche': op['coche']}),
      _ => api.delete('$base/courses/ajouts/${op['id']}'),
    };
  }

  // La semaine telle que ce téléphone la laisse : par-dessus le serveur, ce qui attend. recu : la réponse du serveur à l'article envoyé.
  Json avecEnvois(Json week, List<Json> ops, {Json? recu}) {
    var w = week;
    for (final op in ops) {
      if (op['semaine'] != week['semaine']) continue;
      final ajouts = List<Json>.from(w['ajouts'] ?? const []);
      final id = op['id'];
      w = switch (op['type']) {
        'depense' => {...w, 'depense_reelle': op['montant']},
        'ajout' when ajouts.any((a) => a['id'] == id) => w,
        'ajout' => {...w, 'ajouts': [...ajouts, recu ?? {'id': id, 'nom': op['nom'], 'par': me?['membre']?['nom'], 'coche': false, 'attente': op['retarde'] == true}]},
        'cocher' => {...w, 'ajouts': [for (final a in ajouts) if (a['id'] == id) recu ?? {...a, 'coche': op['coche'], 'attente': op['retarde'] == true} else a]},
        _ => {...w, 'ajouts': [for (final a in ajouts) if (a['id'] != id) a]},
      };
    }
    return w;
  }
}

final _hasard = Random.secure();

// un uuid v4
String nouvelId() {
  final o = [for (var i = 0; i < 16; i++) _hasard.nextInt(256)];
  o[6] = o[6] & 0x0f | 0x40;
  o[8] = o[8] & 0x3f | 0x80;
  final h = [for (final x in o) x.toRadixString(16).padLeft(2, '0')].join();
  return [h.substring(0, 8), h.substring(8, 12), h.substring(12, 16), h.substring(16, 20), h.substring(20)].join('-');
}
