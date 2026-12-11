import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/espaces.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/espaces.dart';
import 'fixtures/serveur.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the single token of an older install becomes the first household, with its saved data', () async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({'questionnaire-etape': 3, 'courses-attente': '[]', 'noter-plus-tard-2026-W39': true, 'courses-vue': 'recette', 'rappels-coupes': true});
    final espaces = await Espaces.lire();
    final e = espaces.courant!;
    expect(espaces.liste, hasLength(1));
    expect(e.jeton, 'tok');
    expect(await const FlutterSecureStorage().read(key: 'jeton'), isNull);
    expect(await jetonAffiche(), 'tok');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(e.cle('questionnaire-etape')), 3);
    expect(prefs.getString(e.cle('courses-attente')), '[]');
    expect(prefs.getBool(e.cle('noter-plus-tard-2026-W39')), isTrue);
    expect(prefs.getInt('questionnaire-etape'), isNull);
    // les réglages du téléphone restent à tous les foyers
    expect(prefs.getString('courses-vue'), 'recette');
    expect(prefs.getBool('rappels-coupes'), isTrue);
    // relu ensuite, rien ne se migre deux fois
    expect((await Espaces.lire()).courant!.id, e.id);
  });

  test('a migration cut short by a failed write or a killed app is replayed without losing the saved data', () async {
    for (final panne in [StockageFragile({'jeton': 'tok'}, ecriture: 'espaces'), StockageFragile({'jeton': 'tok'}, suppression: 'jeton')]) {
      FlutterSecureStorage.setMockInitialValues(panne);
      SharedPreferences.setMockInitialValues({'cache': 'a', 'courses-attente': '[1]'});
      await Espaces.lire();
      panne.reparer();
      final e = (await Espaces.lire()).courant!;
      expect(e.id, 'e1');
      expect(e.jeton, 'tok');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('e1/cache'), 'a');
      expect(prefs.getString('e1/courses-attente'), '[1]');
      expect(await const FlutterSecureStorage().read(key: 'jeton'), isNull);
    }
  });

  test('a household joined but not saved leaves the list and the shown household as they were', () async {
    final stockage = StockageFragile(deuxFoyers(), ecriture: 'espaces');
    FlutterSecureStorage.setMockInitialValues(stockage);
    SharedPreferences.setMockInitialValues({});
    final espaces = await Espaces.lire();
    for (final foyer in [{'id': 'f2', 'nom': 'Les Arcs'}, {'id': 'f3', 'nom': 'Chalet'}]) {
      await expectLater(espaces.ajouter('neuf', foyer), throwsException);
      expect(espaces.actif, 'e1');
      expect([for (final e in espaces.liste) (e.id, e.jeton)], [('e1', 'tok'), ('e2', 'arcs')]);
    }
  });

  test('a fresh install has no household', () async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    expect((await Espaces.lire()).courant, isNull);
  });

  test('a household joined again keeps its place: only its token changes', () async {
    FlutterSecureStorage.setMockInitialValues(deuxFoyers());
    SharedPreferences.setMockInitialValues({});
    final espaces = await Espaces.lire();
    final e = await espaces.ajouter('neuf', {'id': 'f2', 'nom': 'Les Arcs', 'code': 'ARCS2026'});
    expect(e.id, 'e2');
    expect(espaces.liste, hasLength(2));
    expect(espaces.actif, 'e2');
    expect(await jetonAffiche(), 'neuf');

    final autre = await espaces.ajouter('ski', {'id': 'f3', 'nom': 'Chalet', 'code': 'CHALET33'});
    expect(espaces.liste.map((e) => e.nom), ['Foyer Test', 'Les Arcs', 'Chalet']);
    expect(espaces.actif, autre.id);
  });

  test('forgetting a household erases its token and its data, and shows the next one', () async {
    FlutterSecureStorage.setMockInitialValues(deuxFoyers());
    SharedPreferences.setMockInitialValues({'e1/cache': 'a', 'e1/evenement-vu': 'x', 'e2/cache': 'b', 'courses-vue': 'recette'});
    final espaces = await Espaces.lire();
    await espaces.oublier('e1');
    expect(espaces.actif, 'e2');
    expect(await jetonAffiche(), 'arcs');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {'e2/cache', 'courses-vue'});

    await espaces.oublier('e2');
    expect(espaces.courant, isNull);
    expect((await foyersEnregistres())['liste'], isEmpty);
  });

  test('a household created after a forgotten one never takes back its identifier, even after a restart', () async {
    FlutterSecureStorage.setMockInitialValues(deuxFoyers());
    SharedPreferences.setMockInitialValues({});
    await (await Espaces.lire()).oublier('e2');
    final e = await (await Espaces.lire()).ajouter('neuf', {'id': 'f3', 'nom': 'Chalet', 'code': 'CHALET33'});
    expect(e.id, 'e3');
  });

  test('an unreadable list of households falls back on the older token, or on no household', () async {
    for (final brut in ['{pas du json', '[]', '{"liste": 3}']) {
      FlutterSecureStorage.setMockInitialValues({'espaces': brut, 'jeton': 'tok'});
      SharedPreferences.setMockInitialValues({});
      expect((await Espaces.lire()).courant!.jeton, 'tok');
      expect(await jetonAffiche(), 'tok');

      FlutterSecureStorage.setMockInitialValues({'espaces': brut});
      expect((await Espaces.lire()).courant, isNull);
    }
  });

  test('a household created after the list was lost inherits nothing from the households it named', () async {
    for (final perdue in <Map<String, String>>[{}, {'espaces': '{pas du json'}, {'jeton': 'tok'}]) {
      FlutterSecureStorage.setMockInitialValues(perdue);
      SharedPreferences.setMockInitialValues({'e1/cache': 'a', 'e1/courses-attente': '[1]', 'e4/noter-plus-tard-2026-W39': true, 'courses-vue': 'recette'});
      final espaces = await Espaces.lire();
      final e = espaces.courant ?? await espaces.ajouter('neuf', {'id': 'f3', 'nom': 'Chalet', 'code': 'CHALET33'});
      expect(e.id, 'e5');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {'courses-vue'});
    }
  });

  test('a secure storage that cannot be read shows the welcome screen, and the next household takes a new identifier', () async {
    FlutterSecureStorage.setMockInitialValues(StockageAbime());
    SharedPreferences.setMockInitialValues({'e2/cache': 'b'});
    final espaces = await Espaces.lire();
    expect(espaces.courant, isNull);
    expect((await espaces.ajouter('neuf', {'id': 'f3', 'nom': 'Chalet', 'code': 'CHALET33'})).id, 'e3');
  });

  test('the selector follows the name and code read from /moi', () async {
    FlutterSecureStorage.setMockInitialValues(deuxFoyers());
    final espaces = await Espaces.lire();
    await espaces.suivre('e1', {'id': 'f1', 'nom': 'Ma famille', 'code': 'NOUVEAU1'});
    final relus = await Espaces.lire();
    expect(relus.courant!.nom, 'Ma famille');
    expect(relus.courant!.code, 'NOUVEAU1');
  });

  test('the other households of the person join the list with their token, without changing the shown one or doubling', () async {
    FlutterSecureStorage.setMockInitialValues(deuxFoyers());
    SharedPreferences.setMockInitialValues({});
    final emis = <String>[];
    final autres = [
      {'id': 'f2', 'nom': 'Les Arcs', 'code': 'ARCS2026'},
      {'id': 'f3', 'nom': 'Chalet', 'code': 'CHALET33'},
    ];
    final api = Api(client: avecAutres(fakeServer([]), autres, emis: emis), jeton: 'tok');
    final espaces = await Espaces.lire();
    expect(await espaces.synchroniser(api), isTrue);
    // Les Arcs est déjà là avec son jeton : seul le chalet en demande un
    expect(emis, ['f3']);
    expect(espaces.actif, 'e1');
    expect([for (final e in espaces.liste) (e.id, e.nom, e.jeton)], [('e1', 'Foyer Test', 'tok'), ('e2', 'Les Arcs', 'arcs'), ('e3', 'Chalet', 'jeton-f3')]);
    expect(await espaces.synchroniser(api), isFalse);
    expect(emis, ['f3']);
    expect((await Espaces.lire()).liste.map((e) => e.nom), ['Foyer Test', 'Les Arcs', 'Chalet']);
  });

  test('a household forgotten on this phone never comes back by itself, but joining it again brings it back', () async {
    FlutterSecureStorage.setMockInitialValues(deuxFoyers());
    SharedPreferences.setMockInitialValues({});
    final emis = <String>[];
    final api = Api(client: avecAutres(fakeServer([]), [{'id': 'f2', 'nom': 'Les Arcs', 'code': 'ARCS2026'}], emis: emis), jeton: 'tok');
    await (await Espaces.lire()).oublier('e2');
    final relus = await Espaces.lire();
    expect(await relus.synchroniser(api), isFalse);
    expect(emis, isEmpty);
    expect(relus.liste.map((e) => e.nom), ['Foyer Test']);

    await relus.ajouter('neuf', {'id': 'f2', 'nom': 'Les Arcs', 'code': 'ARCS2026'});
    await relus.oublier(relus.actif!);
    expect(relus.ecartes, {'f2'});
    await relus.ajouter('encore', {'id': 'f2', 'nom': 'Les Arcs', 'code': 'ARCS2026'});
    expect((await Espaces.lire()).ecartes, isEmpty);
  });

  test('a server without accounts or no network leaves the list as it was', () async {
    FlutterSecureStorage.setMockInitialValues(deuxFoyers());
    final espaces = await Espaces.lire();
    final ancien = Api(client: MockClient((_) async => json({'erreurs': ['introuvable']}, 404)), jeton: 'tok');
    await expectLater(espaces.synchroniser(ancien), throwsA(isA<ApiError>()));
    expect(espaces.liste, hasLength(2));
  });
}
