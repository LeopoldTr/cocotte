import 'package:batch_cooking/courses/achats.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  // le référentiel du serveur, avec un régime renommé : l'app n'en garde aucune copie
  final renomme = {
    ...referentielFixture,
    'regimes': [
      for (final r in referentielFixture['regimes'] as List) r['cle'] == 'vegetarien' ? {...r, 'resume': 'sans viande ni poisson'} : r,
    ],
  };

  Future<void> ouvrirFoyer(WidgetTester tester, http.Client client) async {
    await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
  }

  testWidgets('the labels come from the server reference, kept for the next launch without network', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    final serveur = fakeServer([]);
    await ouvrirFoyer(tester, MockClient((r) async => r.url.path == '/reference' ? json(renomme) : relayer(serveur, r)));
    expect(find.bySemanticsLabel(RegExp(r'^Marie\. .*sans viande ni poisson.*10.repas par semaine$')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await ouvrirFoyer(tester, MockClient((_) async => throw http.ClientException('hors ligne')));
    expect(find.bySemanticsLabel(RegExp(r'^Marie\. .*sans viande ni poisson.*10.repas par semaine$')), findsOneWidget);
  });

  testWidgets('without any reference yet, a profile hides the diet and allergy choices instead of breaking', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    final serveur = fakeServer([]);
    await ouvrirFoyer(tester, MockClient((r) async => r.url.path == '/reference' ? json({'erreurs': ['indisponible']}, 500) : relayer(serveur, r)));
    await tester.tap(find.byKey(const ValueKey('personne-alex')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('sans porc'), findsOneWidget);
    expect(find.text('végé'), findsNothing);
    expect(find.byTooltip('Modifier les allergies de Alex'), findsNothing);
  });

  test('the shopping groups follow the shelf order of the reference, an unknown shelf last', () {
    final articles = [
      for (final rayon in ['Rayon nouveau', 'Épices', 'Boucherie', 'Fruits et légumes']) {'nom': rayon, 'rayon': rayon},
    ];
    final rayons = List<String>.from(referentielFixture['rayons'] as List);
    expect(grouper(articles, (_) => true, parRecette: false, rayons: rayons).keys, ['Fruits et légumes', 'Boucherie', 'Épices', 'Rayon nouveau']);
    expect(grouper(articles, (_) => true, parRecette: false, rayons: rayons.reversed.toList()).keys, ['Épices', 'Boucherie', 'Fruits et légumes', 'Rayon nouveau']);
  });
}
