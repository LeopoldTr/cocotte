// Un repas resté sans plat se remplit depuis son jour : la feuille de « Remplacer », puis un plat ajouté pour ce seul repas.
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/plan.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  const lien = ValueKey('remplir-samedi-midi');
  const route = '/semaines/2026-W40/plan/repas/6/midi';
  Map<String, Object?> remplie() {
    final s = semainePleine();
    return {...s, 'menu': {...(s['menu']! as Map<String, Object?>), 'non_couverts': <Object>[]}};
  }

  Future<List<String>> ouvrirSamedi(WidgetTester tester, {required DateTime quand}) async {
    final appels = <String>[];
    Object? Function() repondre(String nom, Object? Function() corps) => () {
      appels.add(nom);
      return corps();
    };
    await tester.pumpWidget(
      BatchApp(
        client: serveurPlan(null, {
          'GET $route': repondre('proposer', () => [{...recette, 'id': 'ratatouille', 'nom': 'Ratatouille et quinoa'}]),
          'POST $route': repondre('remplir', remplie),
          'DELETE /semaines/2026-W40/plan/plats/ratatouille': repondre('annuler', semainePleine),
        }),
        today: quand,
      ),
    );
    await tester.pumpAndSettle();
    final jour = find.byKey(const ValueKey('jour-samedi'));
    if (jour.evaluate().isEmpty) await tester.scrollUntilVisible(jour, 200, scrollable: find.byType(Scrollable).first);
    await ouvrirLeJour(tester, 'samedi');
    await tester.pumpAndSettle();
    return appels;
  }

  testWidgets('an empty meal gets a dish from its day, and undoing empties it again', (tester) async {
    final handle = tester.ensureSemantics();
    final appels = await ouvrirSamedi(tester, quand: DateTime(2026, 9, 29, 18));
    await tester.ensureVisible(find.byKey(lien));
    await tester.pumpAndSettle();
    await accessible(tester);
    await tester.tap(find.byKey(lien));
    await tester.pumpAndSettle();
    expect(find.text('Un plat pour samedi midi'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('alternative-ratatouille')));
    await tester.pumpAndSettle();
    expect(find.text('Ratatouille et quinoa prévu samedi midi'), findsOneWidget);
    expect(find.byKey(lien), findsNothing);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.byKey(lien), findsOneWidget);
    expect(appels, ['proposer', 'remplir', 'annuler']);
    handle.dispose();
  });

  testWidgets('a lunch cannot be filled on its own day: it is cooked the evening before', (tester) async {
    await ouvrirSamedi(tester, quand: DateTime(2026, 10, 3, 9));
    expect(find.textContaining('rien de prévu'), findsWidgets);
    expect(find.byKey(lien), findsNothing);
  });
}
