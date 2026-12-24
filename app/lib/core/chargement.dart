part of 'state.dart';

// La semaine active et ses deux voisines, lues du serveur : au rafraîchissement, et pour les rappels d'un foyer qui n'est pas affiché.
extension Chargement on AppState {
  String get _aPreparer => semaineAPreparer(maintenant, departDe(jourSession), sejour);

  Future<void> _loadSemainePassee() async => semainePassee = await api.get('/semaines/${shiftWeek(semaine, -1)}') as Json;

  Future<void> _loadSuivante() async => suivante = await api.get('/semaines/$prochaine') as Json;

  Future<void> _loadTrois() => Future.wait([loadWeek(), _loadSemainePassee(), _loadSuivante()]);

  // les trois s'enregistrent ensemble, une fois lues : la première arrivée effacerait ses voisines du cache
  Future<void> _chargerSemaines() async {
    _rassemble = true;
    try {
      await _lireSemaines();
    } finally {
      _rassemble = false;
    }
  }

  Future<void> _lireSemaines() async {
    semaine = _aPreparer;
    await _loadTrois();
    // le plan visé a déjà commencé et sa session est passée : sans menu (foyer tout neuf, semaine oubliée),
    // le planifier n'a plus de sens, on prépare le suivant ; « ‹ » ramène sur celui en cours. Un séjour garde la sienne : on y mange dès ce soir.
    if (week case final w? when sejour == null && w['menu'] == null && !maintenant.isBefore(debutPlan(w))) {
      semaine = shiftWeek(semaine, 1);
      await _loadTrois();
    }
    await _avancer();
  }

  // Validée alors qu'il ne reste rien à cuisiner sur l'active, la suivante devient l'active sans attendre le vendredi.
  Future<void> _avancer() async {
    if (!avanceeTot(week, suivante)) return;
    semainePassee = week;
    week = suivante;
    semaine = prochaine;
    await _loadSuivante();
  }

  // De quoi connaître ses rappels sans l'afficher : ni recettes ni catalogue ; hors ligne, ce que ce téléphone en gardait.
  Future<void> chargerPourRappels() async {
    try {
      me = await api.get('/moi') as Json;
      await _chargerSemaines();
      await _sauver();
    } on Exception {
      await _restaurer();
    }
  }

  // la dernière semaine d'un séjour n'a pas de suivante
  bool get finDuSejour => sejour != null && affichee.compareTo(sejour!.derniereSemaine(departDe(jourSession))) >= 0;
}
