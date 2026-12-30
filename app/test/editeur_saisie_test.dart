// Une recette écrite à la main ne se perd ni sur un retour, ni faute de réseau.
import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/main.dart';
import 'package:batch_cooking/recettes/recette_editor.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/goldens.dart';
import 'fixtures/plan.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  preparerGoldens('editeur_saisie_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> ouvrir(WidgetTester tester, {Json? existante, bool coupe = false}) async {
    ecran(tester, const Size(360, 740));
    final serveur = serveurPlan();
    final client = MockClient((r) => coupe && r.method != 'GET' ? throw http.ClientException('hors ligne') : relayer(serveur, r));
    await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 29, 18, 40)));
    await tester.pumpAndSettle();
    final onglet = tester.element(find.byKey(const ValueKey('onglet-recettes')));
    final s = AppScope.of(onglet);
    Navigator.of(onglet).push(MaterialPageRoute<void>(builder: (_) => AppScope(state: s, child: RecetteEditor(existing: existante))));
    await tester.pumpAndSettle();
  }

  final editeur = find.byType(RecetteEditor);
  Finder id(String nom) => find.bySemanticsIdentifier(nom);

  for (final (nom, existante) in [('a new recipe', null), ('an existing recipe', recette)]) {
    testWidgets('$nom: back leaves at once when nothing was written, and asks first otherwise', (tester) async {
      await ouvrir(tester, existante: existante);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(editeur, findsNothing);

      await tester.pumpWidget(const SizedBox());
      await ouvrir(tester, existante: existante);
      await tester.enterText(find.byType(TextField).first, 'Soupe du dimanche');
      // la flèche de la page, puis le retour d'Android
      for (final reculer in [() => tester.tap(find.byType(BackButton)), () => tester.binding.handlePopRoute()]) {
        await reculer();
        await tester.pumpAndSettle();
        expect(find.text('Quitter sans enregistrer\u00a0?'), findsOneWidget);
        await tester.tap(id('garder'));
        await tester.pumpAndSettle();
        expect(find.text('Soupe du dimanche'), findsOneWidget);
      }
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(id('confirmer'));
      await tester.pumpAndSettle();
      expect(editeur, findsNothing);
    });
  }

  testWidgets('without network, saving says so and keeps what is written', (tester) async {
    await ouvrir(tester, existante: {...recette, 'etapes': [{'texte': 'Cuire.', 'min': 10}]}, coupe: true);
    await tester.enterText(find.byType(TextField).first, 'Soupe du dimanche');
    await tester.tap(id('editeur-enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Pas de connexion, réessaie plus tard.'), findsOneWidget);
    expect(find.text('Soupe du dimanche'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('what is missing is said in the words of the page, before anything is sent', (tester) async {
    await ouvrir(tester, existante: {...recette, 'cuisine': '', 'nom': ' '});
    await tester.tap(id('editeur-enregistrer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Donne un nom à la recette.'), findsOneWidget);
    expect(find.textContaining('Choisis le type de cuisine, tout en bas.'), findsOneWidget);
    expect(editeur, findsOneWidget);
  });

  testWidgets('a recipe without any step asks for one', (tester) async {
    await ouvrir(tester, existante: {...recette, 'etapes': <Object>[], 'jour_j': ''});
    await tester.tap(id('editeur-enregistrer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Écris au moins une étape'), findsOneWidget);
  });
}
