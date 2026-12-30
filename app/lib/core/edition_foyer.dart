part of 'state.dart';

// Profils et réglages s'enregistrent à chaque geste, envoyés dans l'ordre : affichés tout de suite, rétablis si l'envoi échoue.
mixin _EditionFoyer on ChangeNotifier {
  Api get api;
  Json? get me;
  Json? membre(String id);
  Future<void> loadRecettes();

  Future<void> _envois = Future.value();
  int _modifications = 0;

  Future<void> _enregistrer(List<Json> cibles, Json changements, String chemin) {
    final avant = {
      for (final MapEntry(:key, :value) in changements.entries)
        key: value is Json ? <String, dynamic>{for (final k in value.keys) k: (cibles.first[key] as Json?)?[k]} : cibles.first[key],
    };
    for (final c in cibles) {
      _fusionner(c, changements);
    }
    notifyListeners();
    _modifications++;
    final envoi = _envois.then((_) => api.put(chemin, changements));
    _envois = envoi.then(
      (_) {},
      onError: (Object _) {
        for (final c in cibles) {
          _fusionner(c, avant);
        }
        notifyListeners();
      },
    );
    return envoi;
  }

  // un niveau de profondeur, comme le serveur : profil et préférences partiels s'ajoutent à l'existant
  static void _fusionner(Json cible, Json changements) {
    for (final MapEntry(:key, :value) in changements.entries) {
      cible[key] = value is Json ? <String, dynamic>{...?cible[key] as Json?, ...value} : value;
    }
  }

  Future<void> modifierMembre(String id, Json changements) {
    final envoi = _enregistrer([?membre(id), if (me!['membre']['id'] == id) me!['membre'] as Json], changements, '/membres/$id');
    // ce que chaque recette a que cette personne préfère éviter vient du serveur
    if (changements.containsKey('preferences')) envoi.then((_) => loadRecettes()).ignore();
    return envoi;
  }

  Future<void> regler(Json changements) => _enregistrer([me!['foyer']['reglages'] as Json], changements, '/foyer/reglages');

  Future<Json> ajouterMembre(String nom, num part) async {
    final m = await api.post('/membres', {
      'nom': nom,
      'profil': {'part': part},
    }) as Json;
    (me!['membres'] as List).add(m);
    notifyListeners();
    return m;
  }

  Future<void> retirerMembre(String id) async {
    await api.delete('/membres/$id');
    (me!['membres'] as List).removeWhere((m) => m['id'] == id);
    notifyListeners();
  }
}
