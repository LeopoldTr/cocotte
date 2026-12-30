part of 'state.dart';

// Composer la semaine en cours restée sans menu, pour les repas qui restent (un foyer qui arrive le mercredi) :
// elle devient l'active, jusqu'à la fin de sa session ou de ses jours. Elle ne se remplit jamais sans qu'on l'ait demandé.
extension Reprise on AppState {
  // du jour 1 du plan à son dernier dîner, passé à 21 h comme sur le serveur
  bool _enCours(String id) {
    final debut = debutDe(id);
    return !maintenant.isBefore(debut) && maintenant.isBefore(DateTime(debut.year, debut.month, debut.day + 6, 21));
  }

  bool composable(Json w) => sejour == null && w['menu'] == null && w['objectif'] != 0 && _enCours(w['semaine'] as String);

  // la semaine en cours sans menu, quand on prépare déjà la suivante
  Json? get aComposer => switch (semainePassee) {
    final Json w when affichee == semaine && composable(w) => w,
    _ => null,
  };

  // celle qu'on a choisi de composer, ici ou sur un autre téléphone (en_route), tant qu'il y reste à faire
  String? get _reprenable => sejour != null ? null : [?_reprise, shiftWeek(_aPreparer, -1), _aPreparer].where(_resteAFaire).firstOrNull;

  bool _resteAFaire(String id) {
    final w = semaineDe(id);
    return (id == _reprise || w?['menu']?['en_route'] == true) && _enCours(id) && !sessionFinie(w);
  }

  Future<void> composer(String id) async {
    _reprise = id;
    _vue = null;
    semaineVue = null;
    await refresh();
  }

  // Validée, elle reste l'active après un redémarrage : ses courses et sa cuisine se lisent là. Avant, rouvrir l'app revient à la suivante.
  Future<void> _retenirReprise(String id) async {
    if (id == _reprise) await (await SharedPreferences.getInstance()).setString(cle('reprise'), id);
  }

  void _lireReprise(SharedPreferences prefs) => _reprise ??= prefs.getString(cle('reprise'));

  Future<void> semainePrecedente() => voir(shiftWeek(affichee, -1));

  // « › » depuis la semaine en cours pas encore validée : on y renonce, la suivante redevient l'active
  Future<void> semaineSuivante() async {
    if (affichee != _reprise || affichee != semaine || week?['menu'] != null) return voir(shiftWeek(affichee, 1));
    _reprise = null;
    await refresh();
  }

  Future<void> revenir() => voir(semaine);
}
