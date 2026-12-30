import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/etapes.dart';
import 'fixtures/serveur.dart';

final today = DateTime(2026, 9, 26);

Future<void> toucher(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
  // deux touchers trop proches n'en font qu'un (gants, mains mouillées)
  await tester.pump(const Duration(seconds: 1));
}

// Une étape cochée par erreur se rouvre après la disparition du message, même quand elle finissait sa recette ou la session.
void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  Future<List<String>> ouvrir(WidgetTester tester, {List<Map<String, Object?>>? session}) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    final calls = <String>[];
    await tester.pumpWidget(BatchApp(client: fakeServer(calls, withWeek: true, today: today, orchestree: session), today: today));
    await tester.pumpAndSettle();
    return calls;
  }

  testWidgets('the last step of a recipe reopens from the finished recipe, once the message is gone', (tester) async {
    await ouvrir(tester);
    await ouvrirSession(tester);
    await choisirRecette(tester, 'Salade grecque');
    await tester.tap(find.text('Fait, suivante'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    await toucher(tester, find.text('Revoir les étapes'));
    expect(find.text('Faite'), findsOneWidget);
    expect(find.textContaining('Étape 1 sur 1'), findsOneWidget);
    await toucher(tester, find.text('Rouvrir'));
    expect(find.text('Faite'), findsNothing);
    // cochée à nouveau, la recette redit qu'elle est finie
    await toucher(tester, find.text('Fait, suivante'));
    expect(find.text('Recette terminée : Salade grecque.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a finished session reopens too, from Semaine, whichever recipe the step belongs to', (tester) async {
    final calls = await ouvrir(tester, session: [
      etape([['Cuire la dinde.']], min: 20, pour: ['dinde'], fait: true),
      etape([['Laver la salade.']], pour: ['salade'], fait: true),
    ]);
    expect(find.bySemanticsIdentifier('lancer-session'), findsNothing);
    await tester.scrollUntilVisible(find.text('Revoir les étapes'), 300, scrollable: find.byType(Scrollable).first);
    await toucher(tester, find.text('Revoir les étapes'));
    expect(find.textContaining('Tout est'), findsOneWidget);
    await toucher(tester, find.text('Revoir les étapes'));
    await choisirRecette(tester, 'Salade grecque');
    expect(find.textContaining('Laver la salade'), findsWidgets);
    await toucher(tester, find.text('Rouvrir'));
    expect(calls, contains('PATCH /semaines/2026-W40/session/2'));
    expect(find.text('Fait, suivante'), findsOneWidget);
    await toucher(tester, find.text('Fait, suivante'));
    expect(find.textContaining('Tout est'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
