part of 'state.dart';

// Minuteurs partagés : le serveur les garde dans la semaine ; chaque téléphone programme l'alarme de ceux qu'il voit, pas seulement celui qui l'a lancé.
mixin _Minuteurs on ChangeNotifier {
  Api get api;
  String get semaine;
  Json? get week;
  Rappels? get rappels;
  bool get abandonne;
  void setWeek(Json w);
  DateTime get maintenant;
  void programmerRappels();
  Future<void> refresh();

  List<Json> get minuteurs => List<Json>.from(week?['minuteurs'] ?? const []);

  // la recette affichée en cuisine et l'étape vue par recette : retrouvées en rouvrant la session
  String? platCuisine;
  final Map<String, int> vueCuisine = {};

  final Set<String> _programmes = {};

  void _synchroniserAlarmes(DateTime maintenant) {
    final r = rappels;
    if (r == null || abandonne) return;
    final vus = {for (final m in minuteurs) m['id'] as String: m};
    for (final m in vus.values) {
      final fin = DateTime.parse(m['fin'] as String);
      if (fin.isAfter(maintenant) && _programmes.add(m['id'] as String)) unawaited(r.programmerMinuteur(m['id'] as String, m['nom'] as String, fin));
    }
    for (final id in _programmes.where((id) => !vus.containsKey(id)).toList()) {
      _programmes.remove(id);
      unawaited(r.annulerMinuteur(id));
    }
  }

  // Le même id remplace l'alarme en place : de retour des réglages d'Android, un minuteur déjà lancé profite des alarmes exactes.
  void reprogrammerMinuteurs() {
    _programmes.clear();
    _synchroniserAlarmes(maintenant);
  }

  // Les notifications déjà programmées se réécrivent dans la nouvelle langue, puis les textes du serveur se relisent.
  Future<void> changerLangue() {
    reprogrammerMinuteurs();
    notifyListeners();
    programmerRappels();
    return refresh();
  }

  Future<void> demarrerMinuteur(String nom, num minutes, {String? fin, String? plat, int? etape}) async {
    final reponse = await api.post('/semaines/$semaine/minuteurs', {'nom': nom, 'minutes': minutes, 'fin': ?fin, 'plat': ?plat, 'etape': ?etape}) as Json;
    setWeek({...week!, 'minuteurs': List<Json>.from(reponse['minuteurs'])});
  }

  // Remis après une étape cochée trop tôt ou un appui long : la cuisson n'a pas cessé, il sonne à l'heure prévue (tout de suite si elle vient de passer).
  Future<void> remettreMinuteur(Json m) async {
    if (minuteurs.any((x) => x['id'] == m['id'])) return;
    final reste = DateTime.parse(m['fin'] as String).difference(maintenant).inMilliseconds;
    // sa fin telle quelle : la durée seule y ajouterait l'écart entre l'horloge du téléphone et celle du serveur
    await demarrerMinuteur(m['nom'] as String, reste.clamp(1000, 24 * 3600000) / 60000, fin: reste > 1000 ? m['fin'] as String : null, plat: m['plat'] as String?, etape: m['etape'] as int?);
  }

  // Arrêter un minuteur qui a sonné sur une cuisson termine son étape ; l'annuler avant, non.
  Future<void> arreterMinuteur(Json m, DateTime maintenant) async {
    final reponse = await api.delete('/semaines/$semaine/minuteurs/${m['id']}') as Json;
    final etape = m['etape'] as int?;
    if (etape != null && !DateTime.parse(m['fin'] as String).isAfter(maintenant)) {
      final session = (await api.patch('/semaines/$semaine/session/$etape', {'fait': true}) as Json)['session'];
      setWeek({...week!, 'menu': {...week!['menu'] as Json, 'session': session}, 'minuteurs': List<Json>.from(reponse['minuteurs'])});
      return;
    }
    setWeek({...week!, 'minuteurs': List<Json>.from(reponse['minuteurs'])});
  }
}
