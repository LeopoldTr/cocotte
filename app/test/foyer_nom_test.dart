import 'package:batch_cooking/core/pictos.dart';
import 'package:batch_cooking/foyer/habitudes.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('the household can be renamed from the Foyer tab', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    final calls = <String>[];
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls, corps: corps), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    expect(find.text('Foyer Test'), findsOneWidget);
    await tester.tap(find.byTooltip('Renommer le foyer'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Foyer Test'), findsOneWidget);
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), '  Chez Lou 42 ');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(corps.last, {'PUT /foyer': {'nom': 'Chez Lou 42'}});
    expect(find.text('Chez Lou 42'), findsOneWidget);
    expect(find.text('Foyer Test'), findsNothing);
  });

  testWidgets('cancelling the rename leaves the name and sends nothing', (tester) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    final corps = <Map<String, Object?>>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(<String>[], corps: corps), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foyer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Renommer le foyer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'Autre');
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(corps.where((c) => c.containsKey('PUT /foyer')), isEmpty);
    expect(find.text('Foyer Test'), findsOneWidget);
  });

  testWidgets('tiles of a row share one height, with or without an example line', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Tuiles(
              colonnes: 3,
              children: [
                for (final (i, detail) in <String?>['Thermomix, Monsieur Cuisine…', null, null, null, 'Cookeo…', null, null].indexed)
                  TuileChoix(id: 't$i', picto: Picto.toque, nom: 'Tuile $i', detail: detail, choisi: false, onTap: () {}),
              ],
            ),
          ),
        ),
      ),
    );
    final hauteurs = [for (var i = 0; i < 7; i++) tester.getSize(find.byType(TuileChoix).at(i)).height];
    expect(hauteurs.sublist(0, 3).toSet(), hasLength(1));
    expect(hauteurs.sublist(3, 6).toSet(), hasLength(1));
    expect(hauteurs[0], greaterThan(112));
  });
}
