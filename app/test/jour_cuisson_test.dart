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
          body: JourCuisson(const {'semaine': '2026-W40', 'depart': 7}, nom: 'Raclette', jour: 1, onJour: choisis.add, maintenant: DateTime(2026, 9, 1)),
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

  // mercredi 9 décembre 2026, semaine 50 du lundi 7 : lundi et mardi soir sont passés, mercredi soir aussi après 21 h
  Future<List<bool>> proposables(WidgetTester tester, DateTime maintenant) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JourCuisson(const {'semaine': '2026-W50', 'depart': 1}, key: ValueKey(maintenant), nom: 'Chili', jour: null, onJour: (_) {}, maintenant: maintenant),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Quand la cuisiner : Chili'));
    await tester.pumpAndSettle();
    final etats = [for (var d = 1; d <= 3; d++) tester.widget<PopupMenuItem<int>>(find.ancestor(of: find.byKey(ValueKey('cuisson-$d')), matching: find.byType(PopupMenuItem<int>))).enabled];
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    return etats;
  }

  testWidgets('an evening already past is shown but cannot be chosen', (tester) async {
    expect(await proposables(tester, DateTime(2026, 12, 9, 15)), [false, false, true]);
    expect(await proposables(tester, DateTime(2026, 12, 9, 21)), [false, false, false]);
    expect(await proposables(tester, DateTime(2026, 12, 6, 23)), [true, true, true]);
  });
}
