part of 'state.dart';

// Ce que le téléphone garde d'un foyer entre deux lancements : le cache hors ligne et les nouvelles déjà vues.
extension _Sauvegarde on AppState {
  // Le premier lancement retient seulement où en sont les nouvelles ; ensuite, ce que les autres ont fait depuis s'annonce.
  Future<void> _annoncer() async {
    final evenements = [for (final e in List<Json>.from(me!['evenements'] ?? const [])) (DateTime.parse(e['cree_le']), e)];
    if (evenements.isEmpty) return;
    // un événement « reglages » regroupé garde sa place mais avance sa date : on trie par date
    evenements.sort((a, b) => b.$1.compareTo(a.$1));
    final prefs = await SharedPreferences.getInstance();
    if (abandonne) return;
    final vu = DateTime.tryParse(prefs.getString(cle('evenement-vu')) ?? '');
    await prefs.setString(cle('evenement-vu'), evenements.first.$1.toIso8601String());
    if (vu == null) return;
    final nouveau = evenements.where((e) => e.$1.isAfter(vu) && e.$2['membre'] != me!['membre']['nom']).firstOrNull;
    if (nouveau != null) onEvenement?.call(nouveau.$2);
  }

  Future<void> _restaurer() async {
    final prefs = await SharedPreferences.getInstance();
    final c = lireCache(prefs, cle('cache')) as Json?;
    final r = lireCache(prefs, cle('cache-recettes')) as List?;
    if (c == null || r == null) return;
    me = c['me'];
    // les dessins des ingrédients viennent du catalogue, qui n'est pas gardé : seuls leurs noms le sont
    if (icones.isEmpty) icones = Map<String, String>.from(lireCache(prefs, cle('cache-icones')) as Map? ?? const {});
    recettes = List<Json>.from(r);
    // les dates d'un séjour viennent du foyer, lu à l'instant ; les jours ont pu passer depuis l'enregistrement : chaque semaine se retrouve par son numéro
    _lireReprise(prefs);
    week = c['week'];
    semainePassee = c['semainePassee'];
    suivante = c['suivante'];
    semaine = _reprenable ?? _aPreparer;
    final gardees = [c['week'], c['semainePassee'], c['suivante']];
    Json? gardee(String id) => gardees.where((w) => w?['semaine'] == id).firstOrNull as Json?;
    // la suivante avait pris le relais tôt : on la garde active
    if (c['week']?['semaine'] == prochaine) semaine = prochaine;
    week = gardee(semaine);
    semainePassee = gardee(shiftWeek(semaine, -1));
    suivante = gardee(prochaine);
    if (_prendreLaSuivante()) suivante = null;
    horsLigne = _donneesDu = DateTime.parse(c['le']);
  }
}
