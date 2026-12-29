// En magasin sans réseau : ce qu'on note soi-même (la dépense, ses propres articles) reste à l'écran, puis part une seule fois au retour.
import 'dart:convert';

import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/courses/courses.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/courses.dart';
import 'fixtures/goldens.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  late bool coupe;
  late List<String> recues;
  // le serveur garde les articles par id, comme le vrai ; perdre : la requête arrive, sa réponse non
  late Map<String, Map<String, Object?>> articles;
  late bool perdre;
  num? depense;

  MockClient client() {
    final semaine = coursesPleines(pris: const []);
    final serveur = serveurCourses(semaine);
    return MockClient((r) async {
      if (coupe) throw http.ClientException('hors ligne');
      final chemin = r.url.path;
      final corps = r.body.isEmpty ? const <String, dynamic>{} : jsonDecode(r.body) as Map<String, dynamic>;
      if (r.method == 'GET' && chemin == '/semaines/${semaine['semaine']}') return json({...semaine, 'ajouts': [...articles.values], 'depense_reelle': depense});
      if (chemin.endsWith('/depense')) {
        recues.add('depense ${corps['montant']}');
        return json({'depense_reelle': depense = corps['montant'] as num});
      }
      if (!chemin.contains('/courses/ajouts')) return relayer(serveur, r);
      final id = r.method == 'POST' ? corps['id'] as String : r.url.pathSegments.last;
      recues.add('${r.method} ${corps['nom'] ?? corps['coche'] ?? ''}'.trim());
      if (r.method == 'DELETE') {
        articles.remove(id);
        return http.Response('', 204);
      }
      articles[id] = {'id': id, 'nom': 'lait', 'par': 'Alex', 'coche': false, 'rayon': null, ...?articles[id], ...corps};
      if (perdre) throw http.ClientException('réponse perdue');
      return json(articles[id]!);
    });
  }

  setUp(() {
    coupe = perdre = false;
    recues = [];
    articles = {};
    depense = null;
  });

  Future<void> ouvrir(WidgetTester tester) async {
    ecran(tester, const Size(360, 5000));
    await tester.pumpWidget(BatchApp(client: client(), today: DateTime(2026, 9, 26, 10, 20)));
    await tester.pumpAndSettle();
    await allerAuxCourses(tester);
  }

  Future<void> relancer(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await ouvrir(tester);
  }

  AppState etat(WidgetTester tester) => AppScope.of(tester.element(find.byType(CoursesPage)));

  Future<void> ajouter(WidgetTester tester, String nom) async {
    await tester.tap(find.bySemanticsIdentifier('courses-ajout'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), nom);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  // le réseau revient sans qu'on touche à rien
  Future<void> attendreLeRetour(WidgetTester tester) async {
    coupe = false;
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
  }

  testWidgets('an item added without a network stays listed, survives a restart and leaves once', (tester) async {
    await ouvrir(tester);
    coupe = true;
    await ajouter(tester, 'lait');
    expect(ligneDe('lait'), findsOneWidget);
    expect(find.text('sera envoyé'), findsOneWidget);
    await relancer(tester);
    expect(ligneDe('lait'), findsOneWidget);
    await attendreLeRetour(tester);
    expect(recues, ['POST lait']);
    expect(ligneDe('lait'), findsOneWidget);
    expect(find.text('sera envoyé'), findsNothing);
    expect(etat(tester).horsLigne, isNull);
  });

  testWidgets('an item whose answer got lost is sent again under the same id, not twice', (tester) async {
    await ouvrir(tester);
    perdre = true;
    await ajouter(tester, 'lait');
    perdre = false;
    await attendreLeRetour(tester);
    expect(recues, ['POST lait', 'POST lait']);
    expect(articles, hasLength(1));
    expect(ligneDe('lait'), findsOneWidget);
  });

  testWidgets('my own item is ticked, unticked and removed without a network', (tester) async {
    articles = {'a1': {'id': 'a1', 'nom': 'lait', 'par': 'Alex', 'coche': false, 'rayon': null}};
    await ouvrir(tester);
    coupe = true;
    await tester.tap(ligneDe('lait'));
    await tester.pumpAndSettle();
    expect(etat(tester).listeCourses!['ajouts'].single['coche'], true);
    expect(find.text('Pas de connexion, réessaie plus tard.'), findsNothing);
    await attendreLeRetour(tester);
    expect(recues, ['PATCH true']);
    expect(articles['a1']!['coche'], true);

    articles['a1']!['coche'] = false;
    await relancer(tester);
    coupe = true;
    await tester.tap(find.byTooltip('Supprimer lait'));
    await tester.pumpAndSettle();
    expect(ligneDe('lait'), findsNothing);
    await attendreLeRetour(tester);
    expect((recues.last, articles.length), ('DELETE', 0));
  });

  test('a spend typed without a network is kept, says so to the household state, and only the last amount leaves', () async {
    AppState neuf() => AppState(Api(client: client(), jeton: 'tok'), espace: 'e1', onLogout: () {}, today: DateTime(2026, 9, 26));
    final s = neuf();
    await s.refresh();
    coupe = true;
    for (final montant in [9, 42.35]) {
      expect(await s.envoyer({'type': 'depense', 'semaine': s.semaine, 'montant': montant}), false);
    }
    expect(s.listeCourses!['depense_reelle'], 42.35);
    expect(s.soirDesCourses, isNull);
    final relance = neuf();
    await relance.refresh();
    expect(relance.listeCourses!['depense_reelle'], 42.35);
    coupe = false;
    await relance.refresh();
    expect(recues, ['depense 42.35']);
    expect((relance.envois.length, relance.week!['depense_reelle']), (0, 42.35));
  });

  testWidgets('saving a spend without a network says it is kept', (tester) async {
    depense = 9;
    await ouvrir(tester);
    coupe = true;
    await tester.tap(find.bySemanticsIdentifier('saisir-depense'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '42,35');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pas de réseau : 42,35'), findsOneWidget);
    expect(find.text('42,35\u00a0€'), findsOneWidget);
  });
}
