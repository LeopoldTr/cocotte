import 'dart:async';

import 'package:batch_cooking/core/home.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/espaces.dart';
import 'fixtures/foyer.dart';
import 'fixtures/serveur.dart';

// Un foyer quitté pendant son chargement ne programme, n'annonce ni n'enregistre plus rien.
void main() {
  final today = DateTime(2026, 9, 26);
  late MockClient b;
  late FakeRappels rappels;

  setUp(() {
    b = fakeServer([], moi: lesArcs(moiFixture()));
    rappels = FakeRappels();
    FlutterSecureStorage.setMockInitialValues(deuxFoyers());
  });

  Selecteur selecteur(WidgetTester tester) => AppScope.of(tester.element(find.byType(Home))).selecteur!;

  testWidgets('switching away while the first household still loads leaves only the new one scheduled', (tester) async {
    SharedPreferences.setMockInitialValues({'e1/evenement-vu': '2026-09-20T00:00:00.000Z'});
    final porte = Completer<void>();
    final a = moiRetenu(fakeServer([], withWeek: true), porte);
    await tester.pumpWidget(BatchApp(client: parJeton({'tok': a, 'arcs': b}, b), today: today, rappels: rappels));
    await tester.pump();
    unawaited(selecteur(tester).basculer('e2'));
    await tester.pumpAndSettle();
    expect(rappels.programmes, hasLength(1));
    expect(rappels.depensesProgrammees, hasLength(1));

    porte.complete();
    await tester.pumpAndSettle();
    expect(rappels.programmes, hasLength(1));
    expect(rappels.depensesProgrammees, hasLength(1));
    expect(find.byType(SnackBar), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('e1/evenement-vu'), '2026-09-20T00:00:00.000Z');
    expect(prefs.getString('e1/cache'), isNull);
  });

  testWidgets('a household forgotten while it loads leaves nothing behind, even for the next one created', (tester) async {
    FlutterSecureStorage.setMockInitialValues(deuxFoyers(actif: 'e2'));
    SharedPreferences.setMockInitialValues({'e2/evenement-vu': '2026-09-20T00:00:00.000Z'});
    final porte = Completer<void>();
    final arcs = moiRetenu(b, porte);
    await tester.pumpWidget(BatchApp(client: parJeton({'tok': fakeServer([], withWeek: true), 'arcs': arcs}, b), today: today, rappels: rappels));
    await tester.pump();
    unawaited(selecteur(tester).oublier('e2'));
    await tester.pumpAndSettle();
    porte.complete();
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().where((c) => c.startsWith('e2/')), isEmpty);
    expect(find.byType(SnackBar), findsNothing);
    // le prochain foyer ne reprend pas l'identifiant oublié
    final espaces = await Espaces.lire();
    expect((await espaces.ajouter('neuf', {'id': 'f3', 'nom': 'Chalet', 'code': 'CHALET33'})).id, 'e3');
  });
}
