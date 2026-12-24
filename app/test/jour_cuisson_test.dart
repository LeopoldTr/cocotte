import 'package:batch_cooking/semaine/feuille_plat.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

// Le soir de cuisson s'envoie en jour de la semaine : il reste le même quand le plan change de premier jour.
void main() {
  setUpAll(() => initializeDateFormatting('fr'));

  Future<void> ouvrir(WidgetTester tester, Map<String, Object?> week, {int? jour, required DateTime maintenant, void Function(int?)? onJour}) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: JourCuisson(week, jour: jour, onJour: onJour ?? (_) {}, maintenant: maintenant)),
    ),
  );

  testWidgets('a plan that starts on Sunday still sends and shows the evening as a weekday', (tester) async {
    final handle = tester.ensureSemantics();
    final choisis = <int?>[];
    // la semaine 40 avec une session le samedi : le plan part du dimanche 27 septembre
    await ouvrir(tester, const {'semaine': '2026-W40', 'depart': 7}, jour: 1, maintenant: DateTime(2026, 9, 1), onJour: choisis.add);
    expect(tester.getSemantics(find.byKey(const ValueKey('cuisson-lundi'))), isSemantics(label: 'lundi soir', isChecked: true));
    for (final id in ['dimanche', 'mardi', 'session']) {
      await tester.tap(find.byKey(ValueKey('cuisson-$id')));
    }
    expect(choisis, [7, 2, null]);
    handle.dispose();
  });

  testWidgets('an evening already past is not offered, except the one already chosen', (tester) async {
    // mercredi 9 décembre 2026, semaine 50 du lundi 7 : lundi et mardi soir sont passés, mercredi soir aussi après 21 h
    const week = {'semaine': '2026-W50', 'depart': 1};
    List<bool> proposes() => [for (final j in ['lundi', 'mardi', 'mercredi']) find.byKey(ValueKey('cuisson-$j')).evaluate().isNotEmpty];
    await ouvrir(tester, week, maintenant: DateTime(2026, 12, 9, 15));
    expect(proposes(), [false, false, true]);
    await ouvrir(tester, week, maintenant: DateTime(2026, 12, 9, 21));
    expect(proposes(), [false, false, false]);
    await ouvrir(tester, week, maintenant: DateTime(2026, 12, 6, 23));
    expect(proposes(), [true, true, true]);
    await ouvrir(tester, week, jour: 1, maintenant: DateTime(2026, 12, 9, 15));
    expect(proposes(), [true, false, true]);
  });
}
