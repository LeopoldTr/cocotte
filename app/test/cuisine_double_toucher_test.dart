import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/etapes.dart';
import 'fixtures/foyer.dart';
import 'fixtures/serveur.dart';

// Mains sales, téléphone posé : un doigt qui rebondit ne coche pas une étape jamais lue, et un minuteur lancé sonne vraiment.
void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  // neuves à chaque test : le faux serveur coche dedans
  List<Map<String, Object?>> simples() => [
    for (final texte in ['Laver la salade.', 'Couper la salade.', 'Servir la salade.'])
      etape([
        [texte],
      ], pour: ['salade']),
  ];
  List<Map<String, Object?>> cuissons() => [
    etape([
      ['Cuire ', mesure(15, 'min'), '.'],
    ], pour: ['dinde'], minuteurs: [15]),
    ...simples(),
  ];

  Future<List<String>> ouvrir(WidgetTester tester, List<Map<String, Object?>> session, {FakeRappels? rappels, Duration avance = Duration.zero}) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    final today = DateTime(2026, 9, 26);
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls, withWeek: true, today: today, orchestree: session, avance: avance), today: today, rappels: rappels));
    await tester.pumpAndSettle();
    await ouvrirSession(tester);
    return calls;
  }

  Future<void> toucherDeuxFois(WidgetTester tester, Finder bouton) async {
    final ou = tester.getCenter(bouton);
    await tester.tapAt(ou);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(ou);
    await tester.pumpAndSettle();
  }

  Iterable<String> coches(List<String> calls) => calls.where((c) => c.startsWith('PATCH') && c.contains('/session/'));

  testWidgets('a double tap on « Fait, suivante » ticks one step, and the next tap still works', (tester) async {
    final calls = await ouvrir(tester, simples());
    await toucherDeuxFois(tester, find.text('Fait, suivante'));
    expect(coches(calls), hasLength(1));
    expect(find.textContaining('Étape 2 sur 3'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Fait, suivante'));
    await tester.pumpAndSettle();
    expect(coches(calls), hasLength(2));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a double tap that starts a timer does not tick the first step of the recipe that takes over', (tester) async {
    final calls = await ouvrir(tester, cuissons());
    await toucherDeuxFois(tester, find.text('Lancer 15 min'));
    expect(calls.where((c) => c.startsWith('POST') && c.endsWith('/minuteurs')), hasLength(1));
    expect(coches(calls), isEmpty);
    expect(find.textContaining('Étape 1 sur 3'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('someone who joined by code is asked for notifications at the first timer', (tester) async {
    final rappels = FakeRappels(autorise: false);
    await ouvrir(tester, cuissons(), rappels: rappels);
    expect(rappels.demandes, 0);
    await tester.tap(find.text('Lancer 15 min'));
    await tester.pumpAndSettle();
    expect(rappels.demandes, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('notifications refused: the first timer says it will stay silent with the app closed', (tester) async {
    final rappels = _Refuse();
    await ouvrir(tester, cuissons(), rappels: rappels);
    await tester.tap(find.text('Lancer 15 min'));
    await tester.pumpAndSettle();
    // après « Tu passes à Salade grecque »
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.textContaining('Android bloque les notifications'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a step ticked before its timer rang, then undone, gets its timer back with the same end, even when the two clocks differ', (tester) async {
    final rappels = FakeRappels();
    final calls = await ouvrir(tester, cuissons(), rappels: rappels, avance: const Duration(minutes: 3));
    await tester.tap(find.text('Lancer 15 min'));
    await tester.pumpAndSettle();
    // l'app est passée à la salade : retour à la dinde, dont la cuisson tourne
    await tester.tap(find.text('Rester'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tester.tap(find.text('Déjà fait'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.startsWith('DELETE') && c.contains('/minuteurs/')), hasLength(1));
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(rappels.minuteursProgrammes, hasLength(2));
    final (_, nomAvant, finAvant) = rappels.minuteursProgrammes.first;
    final (_, nomApres, finApres) = rappels.minuteursProgrammes.last;
    expect((nomApres, finApres), (nomAvant, finAvant));
    // de nouveau lié à son étape : on ne propose pas de le relancer
    expect(find.text('Lancer 15 min'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('exact alarms allowed after the timer started: back in the app, it is scheduled again', (tester) async {
    final rappels = FakeRappels()..alarmesExactes = false;
    await ouvrir(tester, cuissons(), rappels: rappels);
    await tester.tap(find.text('Lancer 15 min'));
    await tester.pumpAndSettle();
    final minuteur = rappels.minuteursProgrammes.single;
    rappels.alarmesExactes = true;
    for (final etat in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(etat);
    }
    await tester.pumpAndSettle();
    expect(rappels.minuteursProgrammes, [minuteur, minuteur]);
    await tester.pumpWidget(const SizedBox());
  });
}

class _Refuse extends FakeRappels {
  _Refuse() : super(autorise: false);

  @override
  Future<bool> demanderPermission() async => false;
}
