part of 'state.dart';

// La semaine active et ses deux voisines, lues du serveur : au rafraîchissement, et pour les rappels d'un foyer qui n'est pas affiché.
extension Chargement on AppState {
  String get _aPreparer => semaineAPreparer(maintenant, departDe(jourSession), sejour);

  // Le plan visé a déjà commencé et sa session est passée : sans menu (foyer tout neuf, semaine oubliée),
  // le planifier n'a plus de sens, on prépare le suivant ; « ‹ » ramène sur celui en cours. Un séjour garde la sienne : on y mange dès ce soir.
  // Une relecture y va tout droit : repasser par la semaine sautée la montrerait à choisir.
  String get _active {
    if (_reprenable case final id?) return id;
    final id = _aPreparer;
    final w = semaineDe(id);
    final sautee = sejour == null && w != null && w['menu'] == null && !maintenant.isBefore(dateDuJour(w, dejaPrevus(w) + 1));
    return sautee ? shiftWeek(id, 1) : id;
  }

  Future<void> _loadSemainePassee() async => semainePassee = await api.get('/semaines/${shiftWeek(semaine, -1)}') as Json;

  Future<void> _loadSuivante() async => suivante = await api.get('/semaines/$prochaine') as Json;

  Future<void> _loadTrois() => Future.wait([loadWeek(), _loadSemainePassee(), _loadSuivante()]);

  Future<void> _chargerSemaines() async {
    semaine = _active;
    await _loadTrois();
    // ce qu'on vient de lire peut la faire sauter, ou y revenir : l'autre téléphone l'a validée
    if (_active case final id when id != semaine) {
      semaine = id;
      await _loadTrois();
    }
    await _avancer();
  }

  // Validée alors qu'il ne reste rien à cuisiner sur l'active, la suivante devient l'active sans attendre le vendredi.
  Future<void> _avancer() async {
    if (_prendreLaSuivante()) await _loadSuivante();
  }

  bool _prendreLaSuivante() {
    if (semaine == _reprenable || !avanceeTot(week, suivante)) return false;
    semainePassee = week;
    week = suivante;
    semaine = prochaine;
    return true;
  }

  // De quoi connaître ses rappels sans l'afficher : ni recettes ni catalogue ; hors ligne, ce que ce téléphone en gardait.
  Future<void> chargerPourRappels() async {
    try {
      me = await api.get('/moi') as Json;
      _lireReprise(await SharedPreferences.getInstance());
      await _chargerSemaines();
      await _sauver();
    } on Exception {
      await _restaurer();
    }
  }

  // la dernière semaine d'un séjour n'a pas de suivante
  bool get finDuSejour => sejour != null && affichee.compareTo(sejour!.derniereSemaine(departDe(jourSession))) >= 0;
}
