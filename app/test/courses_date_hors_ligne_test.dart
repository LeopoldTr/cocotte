// Sans réseau, un article reste sous les yeux quand on le coche ou qu'on note sa date, même s'il était « à acheter plus tard » ou déjà pris.
import 'dart:convert';

import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'courses_peremption_test.dart' show semaineAvecPeremption;
import 'fixtures/courses.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  var coupe = false;
  setUp(() => coupe = false);

  Future<void> ouvrir(WidgetTester tester, {List<Json> cochees = const []}) async {
    tester.view.physicalSize = const Size(1200, 6000);
    addTearDown(tester.view.reset);
    final serveur = fakeServer([]);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async {
          if (coupe) throw http.ClientException('hors ligne');
          if (r.method == 'PUT' && r.url.path.startsWith('/semaines/2026-W40/courses/')) {
            return json({...jsonDecode(r.body) as Json, 'nom': r.url.pathSegments.last, 'acheter': false, 'par': 'Alex'});
          }
          return switch ('${r.method} ${r.url.path}') {
            'GET /recettes' => json([recette, satay]),
            'GET /semaines/2026-W40' => json({...semaineAvecPeremption(), 'cochees': cochees}),
            _ => await relayer(serveur, r),
          };
        }),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
  }

  Future<void> choisirLe26(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.tap(find.text('26'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  for (final dejaVu in [false, true]) {
    testWidgets('an item to buy later stays on the list, ticked, then dated${dejaVu ? ', the loss of network already known' : ''}', (tester) async {
      await ouvrir(tester);
      coupe = true;
      if (dejaVu) {
        await tester.tap(find.text('riz basmati'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('blanc de poulet'));
      await tester.pumpAndSettle();
      if (!dejaVu) await ouvrirPris(tester, 'Boucherie');
      expect(find.text('blanc de poulet'), findsOneWidget);
      expect(estCoche(tester, 'blanc de poulet'), isTrue);
      await tester.tap(find.widgetWithText(SnackBarAction, 'Noter'));
      await choisirLe26(tester);
      expect(find.text('blanc de poulet'), findsOneWidget);
      expect(estCoche(tester, 'blanc de poulet'), isTrue);
      expect(find.textContaining('À consommer avant le'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('a double tap on OK notes the date and ticks nothing under the button', (tester) async {
    await ouvrir(tester);
    await tester.tap(find.text('blanc de poulet'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SnackBarAction, 'Noter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('26'));
    final ou = tester.getCenter(find.text('OK'));
    await tester.tapAt(ou);
    await tester.pump(const Duration(milliseconds: 120));
    final voiles = tester.widgetList<AbsorbPointer>(find.byType(AbsorbPointer)).where((x) => x.absorbing);
    expect(voiles, isNotEmpty);
    await tester.tapAt(ou);
    await tester.pumpAndSettle();
    expect(estCoche(tester, 'riz basmati'), isFalse);
    // passé ce délai, la liste répond de nouveau
    await tester.tap(find.text('riz basmati'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('dating an item bought before the network went leaves it among what is taken', (tester) async {
    await ouvrir(tester, cochees: [
      for (final nom in ['blanc de poulet', 'tomate']) {'nom': nom, 'achat': nom == 'tomate' ? '1 kg' : '600 g', 'par': 'Alex', 'acheter': false, 'a_jour': true, 'peremption': null, 'peremption_courte': false},
    ]);
    coupe = true;
    for (final (rayon, nom) in [('Boucherie', 'blanc de poulet'), ('Fruits et légumes', 'tomate')]) {
      await ouvrirPris(tester, rayon);
      await tester.tap(find.byKey(ValueKey('peremption-${nom.replaceAll(' ', '-')}')));
      await choisirLe26(tester);
      expect(find.text(nom), findsOneWidget);
      expect(find.byKey(ValueKey('peremption-${nom.replaceAll(' ', '-')}')), findsOneWidget);
      expect(find.textContaining('À consommer avant le'), findsWidgets);
    }
    await tester.pumpWidget(const SizedBox());
  });
}
