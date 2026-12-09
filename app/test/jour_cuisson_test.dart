import 'package:batch_cooking/semaine/jour_cuisson.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

// Le soir de cuisson s'envoie en jour de la semaine : il reste le même quand le plan change de premier jour.
void main() {
  setUpAll(() => initializeDateFormatting('fr'));

  testWidgets('a plan that starts on Sunday still sends and shows the evening as a weekday', (tester) async {
    final choisis = <int?>[];
    // la semaine 40 avec une session le samedi : le plan part du dimanche 27 septembre
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JourCuisson(const {'semaine': '2026-W40', 'depart': 7}, nom: 'Raclette', jour: 1, onJour: choisis.add),
        ),
      ),
    );
    expect(find.text('Cuisinée lundi soir'), findsOneWidget);
    await tester.tap(find.byTooltip('Quand la cuisiner : Raclette'));
    await tester.pumpAndSettle();
    // le jour 1 du plan est un dimanche, le jour 2 un lundi
    expect(find.byKey(const ValueKey('cuisson-1')), findsOneWidget);
    expect(find.text('Dimanche soir'), findsOneWidget);
    await tester.tap(find.text('Dimanche soir'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Quand la cuisiner : Raclette'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mardi soir'));
    await tester.pumpAndSettle();
    expect(choisis, [7, 2]);
  });
}
