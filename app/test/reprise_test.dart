// Android ferme l'app en arrière-plan quand il manque de mémoire : en revenant, on retrouve l'onglet qu'on avait laissé.
import 'package:batch_cooking/core/barre.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/plan.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  Onglet actif(WidgetTester tester) => tester.widget<BarreOnglets>(find.byType(BarreOnglets)).actif;

  for (final o in Onglet.values) {
    testWidgets('closed by Android on ${o.name}, the app opens there again', (tester) async {
      await tester.pumpWidget(BatchApp(client: serveurPlan(), today: DateTime(2026, 9, 29, 18, 40)));
      await tester.pumpAndSettle();
      expect(actif(tester), Onglet.semaine);
      await tester.tap(find.bySemanticsIdentifier('onglet-${o.name}'));
      await tester.pumpAndSettle();
      await tester.restartAndRestore();
      await tester.pumpAndSettle();
      expect(actif(tester), o);
      expect(tester.takeException(), isNull);
    });
  }
}
