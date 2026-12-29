// Un premier chargement raté ne se fait passer ni pour un foyer sans recette, ni pour une page vide : chaque onglet le dit et propose de réessayer.
import 'package:batch_cooking/core/barre.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures/goldens.dart';
import 'fixtures/plan.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  for (final o in Onglet.values) {
    testWidgets('${o.name}, never loaded, says so and loads on « Réessayer »', (tester) async {
      ecran(tester, const Size(360, 740));
      var coupe = true;
      final serveur = serveurPlan();
      final client = MockClient((r) => coupe ? throw http.ClientException('hors ligne') : relayer(serveur, r));
      await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 29, 18, 40)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('onglet-${o.name}')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Effacer la recherche'), findsNothing);
      final reessayer = find.text('Réessayer').hitTestable();
      expect(reessayer, findsOneWidget);
      coupe = false;
      await tester.tap(reessayer);
      await tester.pumpAndSettle();
      expect(find.text('Réessayer').hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
