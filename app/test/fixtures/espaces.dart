import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/testing.dart';

import 'serveur.dart';

// Les foyers que le téléphone garde, tels qu'écrits dans le stockage sécurisé.
Future<Map<String, dynamic>> foyersEnregistres() async =>
    jsonDecode(await const FlutterSecureStorage().read(key: 'espaces') ?? '{"actif": null, "liste": []}') as Map<String, dynamic>;

Future<String?> jetonAffiche() async {
  final d = await foyersEnregistres();
  return (d['liste'] as List).cast<Map<String, dynamic>>().where((e) => e['id'] == d['actif']).firstOrNull?['jeton'] as String?;
}

// une donnée enregistrée du foyer affiché (questionnaire-etape, evenement-vu…)
Future<String> cleAffichee(String cle) async => '${(await foyersEnregistres())['actif']}/$cle';

// Deux foyers déjà sur le téléphone : « Foyer Test » (jeton tok, affiché) et « Les Arcs » (jeton arcs).
Map<String, String> deuxFoyers({String actif = 'e1'}) => {
  'espaces': jsonEncode({
    'actif': actif,
    'liste': [
      {'id': 'e1', 'jeton': 'tok', 'nom': 'Foyer Test', 'foyer': 'f1', 'code': 'ABCDEFGH'},
      {'id': 'e2', 'jeton': 'arcs', 'nom': 'Les Arcs', 'foyer': 'f2', 'code': 'ARCS2026'},
    ],
  }),
};

// Un faux serveur par foyer, choisi par le jeton ; sans jeton (créer, rejoindre), le serveur [anonyme].
MockClient parJeton(Map<String, MockClient> serveurs, MockClient anonyme) => MockClient((r) {
  final jeton = r.headers['authorization']?.replaceFirst('Bearer ', '');
  return relayer(jeton == null ? anonyme : serveurs[jeton] ?? MockClient((_) async => json({'erreurs': ['jeton inconnu']}, 401)), r);
});

// le serveur du foyer affiché qui connaît [autres], les autres foyers de la personne ; [emis] reçoit chaque foyer dont un jeton a été demandé
MockClient avecAutres(MockClient serveur, List<Map<String, dynamic>> autres, {List<String>? emis}) => MockClient((r) async {
  final id = RegExp(r'^/moi/espaces/([^/]+)$').firstMatch(r.url.path)?[1];
  if (r.method == 'GET' && r.url.path == '/moi/espaces') return json({'espaces': autres});
  if (r.method != 'POST' || id == null) return relayer(serveur, r);
  emis?.add(id);
  return json({'foyer': autres.firstWhere((f) => f['id'] == id), 'membre': {'id': 'm9', 'nom': 'Léo'}, 'jeton': 'jeton-$id'});
});

// le /moi de [serveur] attend que [porte] s'ouvre : un chargement encore en route
MockClient moiRetenu(MockClient serveur, Completer<void> porte) => MockClient((r) async {
  if (r.url.path == '/moi') await porte.future;
  return relayer(serveur, r);
});

// le second foyer, tel que /moi le rend : son nom, son code, ses deux personnes
Map<String, dynamic> lesArcs(Map<String, dynamic> moi) => moi
  ..['foyer'] = {...moi['foyer'] as Map<String, dynamic>, 'id': 'f2', 'nom': 'Les Arcs', 'code': 'ARCS2026'};

// un stockage sécurisé qui lève à chaque lecture, comme un trousseau Android abîmé
class StockageAbime extends MapBase<String, String> {
  @override
  String? operator [](Object? key) => throw StateError('stockage illisible');
  @override
  void operator []=(String key, String value) {}
  @override
  void clear() {}
  @override
  Iterable<String> get keys => const [];
  @override
  String? remove(Object? key) => null;
}

// un stockage sécurisé dont l'écriture ou la suppression d'une clé échoue, comme une app tuée à cet instant
class StockageFragile extends MapBase<String, String> {
  StockageFragile(Map<String, String> initial, {this.ecriture, this.suppression}) : _d = {...initial};

  final Map<String, String> _d;
  String? ecriture;
  String? suppression;

  void reparer() => ecriture = suppression = null;

  @override
  String? operator [](Object? key) => _d[key];
  @override
  void operator []=(String key, String value) => key == ecriture ? throw Exception('écriture impossible') : _d[key] = value;
  @override
  void clear() => _d.clear();
  @override
  Iterable<String> get keys => _d.keys;
  @override
  String? remove(Object? key) => key == suppression ? throw Exception('suppression impossible') : _d.remove(key);
}
