import 'dart:async';

import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/etapes.dart';
import 'fixtures/serveur.dart';

// Avancer d'étape : la vue bouge tout de suite, l'enregistrement suit (en fond, avec repli si le serveur refuse),
// et le swipe est une autre façon d'y naviguer, à côté des flèches — jamais une façon de la cocher.
void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('ticking a step shows the next one right away, before the server confirms it', (tester) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final today = DateTime(2026, 9, 26);
    final serveur = fakeServer([], withWeek: true, today: today);
    final reponse = Completer<void>();
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async {
          if (r.method == 'PATCH' && r.url.path.startsWith('/semaines/2026-W40/session/')) await reponse.future;
          return relayer(serveur, r);
        }),
        today: today,
      ),
    );
    await tester.pumpAndSettle();
    await ouvrirSession(tester);
    expect(find.textContaining('Étape 1 sur 2'), findsOneWidget);
    await tester.tap(find.text('Déjà fait'));
    await tester.pump();
    // la vue avance tout de suite ; le PATCH n'a pas encore répondu
    expect(find.textContaining('Étape 2 sur 2'), findsOneWidget);
    expect(find.text('Étape 1 faite'), findsNothing);
    reponse.complete();
    await tester.pumpAndSettle();
    expect(find.text('Étape 1 faite'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a step the server refuses goes back to where it was, unticked, with a retry', (tester) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final today = DateTime(2026, 9, 26);
    final serveur = fakeServer([], withWeek: true, today: today);
    var refuser = true;
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async {
          if (r.method == 'PATCH' && r.url.path.startsWith('/semaines/2026-W40/session/') && refuser) {
            return json({'erreurs': ['erreur serveur']}, 500);
          }
          return relayer(serveur, r);
        }),
        today: today,
      ),
    );
    await tester.pumpAndSettle();
    await ouvrirSession(tester);
    expect(find.textContaining('Étape 1 sur 2'), findsOneWidget);
    await tester.tap(find.text('Déjà fait'));
    await tester.pumpAndSettle();
    // revenue à l'étape d'origine, toujours décochée
    expect(find.textContaining('Étape 1 sur 2'), findsOneWidget);
    expect(find.textContaining('Faite'), findsNothing);
    expect(find.text('Étape non enregistrée'), findsOneWidget);

    refuser = false;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Étape 2 sur 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('swiping the step moves to the next or previous one, same as the arrows, without ticking it', (tester) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    final today = DateTime(2026, 9, 26);
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls, withWeek: true, today: today), today: today));
    await tester.pumpAndSettle();
    await ouvrirSession(tester);
    expect(find.textContaining('Étape 1 sur 2'), findsOneWidget);
    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.textContaining('Étape 2 sur 2'), findsOneWidget);
    await tester.fling(find.byType(PageView), const Offset(400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.textContaining('Étape 1 sur 2'), findsOneWidget);
    // naviguer ne coche rien : aucun appel au serveur
    expect(calls.where((c) => c.startsWith('PATCH')), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
