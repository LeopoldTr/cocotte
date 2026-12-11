import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

// Un foyer connu de ce téléphone : son jeton d'appareil, et de quoi le montrer dans le sélecteur.
class Espace {
  Espace({required this.id, required this.jeton, this.nom = '', this.foyer, this.code});

  factory Espace.lire(Map<String, dynamic> e) =>
      Espace(id: e['id'] as String, jeton: e['jeton'] as String, nom: e['nom'] as String? ?? '', foyer: e['foyer'] as String?, code: e['code'] as String?);

  // identifiant local : il préfixe les données que ce téléphone garde pour ce foyer
  final String id;
  String jeton;
  String nom;
  String? foyer;
  String? code;

  Json get json => {'id': id, 'jeton': jeton, 'nom': nom, 'foyer': foyer, 'code': code};

  String cle(String cle) => '$id/$cle';
}

// Ce que le sélecteur de foyer demande à l'app : la liste du téléphone, complétée par les autres foyers de la personne.
abstract interface class Selecteur {
  List<Espace> get espaces;
  String? get actif;
  Future<void> synchroniser();
  Future<void> basculer(String id);
  Future<void> oublier(String id);
  void ajouter({required bool creer, String? code});
}

// les données enregistrées propres à un foyer ; la vue des courses, les rappels coupés ou la mise à jour repoussée sont du téléphone
const clesEspace = ['cache', 'cache-recettes', 'evenement-vu', 'questionnaire-etape', 'courses-attente', 'cuisine-attente', 'depense-plus-tard'];

// le numéro du foyer qui préfixe une donnée enregistrée (e3/cache → 3)
int? _numero(String cle) => switch (RegExp(r'^e(\d+)/').firstMatch(cle)) {
  final m? => int.parse(m[1]!),
  null => null,
};

// le plus grand numéro qui a laissé des données : jamais redonné, même si la liste s'est perdue
int _numeroVu(SharedPreferences prefs) => prefs.getKeys().map(_numero).nonNulls.fold(0, max);

bool _propreAuFoyer(String cle) => clesEspace.contains(cle) || cle.startsWith('noter-plus-tard-');

const _stockage = FlutterSecureStorage();
const _cle = 'espaces';

// Les foyers de ce téléphone et celui affiché, gardés avec leurs jetons dans le stockage sécurisé.
class Espaces {
  Espaces._(this.liste, this.actif, [this._dernier = 0, Set<String>? ecartes]) : ecartes = ecartes ?? {};

  final List<Espace> liste;
  String? actif;
  // le plus grand numéro jamais donné : un foyer oublié ne prête pas le sien au suivant
  int _dernier;
  // les foyers (id serveur) oubliés ici : la synchronisation ne les ramène plus, seuls les rejoindre ou les créer le font
  final Set<String> ecartes;

  Espace? get courant => liste.where((e) => e.id == actif).firstOrNull;

  // stockage sécurisé injoignable : l'accueil plutôt qu'une attente sans fin
  static Future<Espaces> lire() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      return await _lire(prefs);
    } on Object {
      return Espaces._([], null, _numeroVu(prefs));
    }
  }

  static Future<Espaces> _lire(SharedPreferences prefs) async {
    final espaces = _decoder(await _stockage.read(key: _cle)) ?? Espaces._([], null);
    espaces._dernier = max(espaces._dernier, _numeroVu(prefs));
    final jeton = await _stockage.read(key: 'jeton');
    if (jeton != null) await espaces._migrer(prefs, jeton);
    // les données d'un foyer absent de la liste (perdue, restaurée sans elle) ne passent à aucun autre
    final ids = {for (final e in espaces.liste) e.id};
    for (final cle in prefs.getKeys().where((c) => _numero(c) != null && !ids.contains(c.split('/').first)).toList()) {
      await prefs.remove(cle);
    }
    return espaces;
  }

  // l'unique jeton d'avant les foyers multiples devient un foyer, enregistré avant d'y déplacer ses données : rejouable si coupée
  Future<void> _migrer(SharedPreferences prefs, String jeton) async {
    final e = liste.where((e) => e.jeton == jeton).firstOrNull ?? _nouveau(jeton);
    await _ecrire();
    for (final cle in prefs.getKeys().where(_propreAuFoyer).toList()) {
      await _copier(prefs, cle, e.cle(cle));
      await prefs.remove(cle);
    }
    await _stockage.delete(key: 'jeton');
  }

  // illisible (stockage abîmé) : comme absent, l'ancien jeton ou l'accueil prennent le relais
  static Espaces? _decoder(String? brut) {
    try {
      if (brut == null) return null;
      final d = jsonDecode(brut) as Json;
      return Espaces._(
        [for (final e in d['liste'] as List) Espace.lire(e as Json)],
        d['actif'] as String?,
        d['dernier'] as int? ?? 0,
        {...(d['ecartes'] as List? ?? const []).cast<String>()},
      );
    } on Object {
      return null;
    }
  }

  int get _plusGrand => liste.map((e) => int.tryParse(e.id.substring(1)) ?? 0).fold(_dernier, max);

  Espace _nouveau(String jeton) {
    _dernier = _plusGrand + 1;
    final e = Espace(id: 'e$_dernier', jeton: jeton);
    liste.add(e);
    actif = e.id;
    return e;
  }

  String _json(List<Espace> l, String? a, int d, Set<String> x) => jsonEncode({'actif': a, 'dernier': d, 'ecartes': [...x], 'liste': [for (final e in l) e.json]});

  Future<void> _ecrire() => _stockage.write(key: _cle, value: _json(liste, actif, _dernier, ecartes));

  // un foyer déjà sur ce téléphone garde sa place et ses données : seul son jeton change ; afficher : false le range sans quitter l'affiché
  Future<Espace> ajouter(String jeton, Json foyer, {bool afficher = true}) async {
    final connu = liste.where((e) => e.foyer != null && e.foyer == foyer['id']).firstOrNull;
    final numero = connu == null ? _plusGrand + 1 : _dernier;
    final e = Espace(
      id: connu?.id ?? 'e$numero',
      jeton: jeton,
      foyer: foyer['id'] as String?,
      nom: foyer['nom'] as String? ?? connu?.nom ?? '',
      code: foyer['code'] as String? ?? connu?.code,
    );
    final apres = [for (final x in liste) identical(x, connu) ? e : x, if (connu == null) e];
    final affiche = afficher ? e.id : actif;
    final ecartesApres = {...ecartes}..remove(foyer['id']);
    // écrit avant de changer la mémoire : un échec laisse la liste et le foyer affiché tels quels
    await _stockage.write(key: _cle, value: _json(apres, affiche, numero, ecartesApres));
    liste
      ..clear()
      ..addAll(apres);
    actif = affiche;
    _dernier = numero;
    ecartes
      ..clear()
      ..addAll(ecartesApres);
    return e;
  }

  bool _connu(Object? foyer) => ecartes.contains(foyer) || liste.any((e) => e.foyer == foyer);

  Future<bool>? _synchro;

  // Les autres foyers de la personne s'ajoutent avec un jeton pour ce téléphone ; rend true si la liste a grandi.
  Future<bool> synchroniser(Api api) => _synchro ??= _synchroniser(api).whenComplete(() => _synchro = null);

  Future<bool> _synchroniser(Api api) async {
    var ajoute = false;
    for (final f in ((await api.get('/moi/espaces') as Json)['espaces'] as List).cast<Json>()) {
      if (_connu(f['id'])) continue;
      final r = await api.post('/moi/espaces/${f['id']}') as Json;
      // rejoint ou oublié pendant la demande : la liste du téléphone a déjà tranché
      if (_connu(f['id'])) continue;
      await ajouter(r['jeton'] as String, r['foyer'] as Json, afficher: false);
      ajoute = true;
    }
    return ajoute;
  }

  Future<void> activer(String id) async {
    actif = id;
    await _ecrire();
  }

  // le nom ou le code ont pu changer depuis un autre téléphone : le sélecteur suit /moi
  Future<void> suivre(String id, Json foyer) async {
    final e = liste.where((e) => e.id == id).firstOrNull;
    if (e == null || (e.nom == foyer['nom'] && e.code == foyer['code'] && e.foyer == foyer['id'])) return;
    e
      ..nom = foyer['nom'] as String
      ..code = foyer['code'] as String?
      ..foyer = foyer['id'] as String?;
    await _ecrire();
  }

  // oublier un foyer efface son jeton et ses données de ce téléphone ; le premier des autres prend la place
  Future<void> oublier(String id) async {
    _dernier = _plusGrand;
    if (liste.where((e) => e.id == id).firstOrNull?.foyer case final foyer?) ecartes.add(foyer);
    liste.removeWhere((e) => e.id == id);
    if (actif == id) actif = liste.firstOrNull?.id;
    final prefs = await SharedPreferences.getInstance();
    for (final cle in prefs.getKeys().where((c) => c.startsWith('$id/')).toList()) {
      await prefs.remove(cle);
    }
    await _ecrire();
  }
}

Future<void> _copier(SharedPreferences prefs, String de, String vers) async {
  switch (prefs.get(de)) {
    case final String v:
      await prefs.setString(vers, v);
    case final int v:
      await prefs.setInt(vers, v);
    case final bool v:
      await prefs.setBool(vers, v);
  }
}
