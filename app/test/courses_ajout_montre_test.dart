// Sur un petit téléphone : l'article qu'on vient d'ajouter se voit sans le chercher, et aucun message ne cache « Ajouter ».
import 'dart:convert';

import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/courses.dart';
import 'fixtures/goldens.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> ouvrir(WidgetTester tester, {String? rayon, bool coupe = false, double hauteur = 740}) async {
    ecran(tester, Size(360, hauteur));
    final semaine = coursesPleines(pris: const []);
    // un article frais : le cocher propose de noter sa date
    for (final c in List<Map<String, dynamic>>.from((semaine['rapport'] as Map)['courses'] as List)) {
      c['perissable'] = c['nom'] == 'épinards frais';
    }
    final serveur = serveurCourses(semaine);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async {
          if (r.method == 'POST' && r.url.path.endsWith('/courses/ajouts')) {
            await Future<void>.delayed(const Duration(milliseconds: 400));
            if (coupe) throw http.ClientException('hors ligne');
            return json({...jsonDecode(r.body) as Map<String, dynamic>, 'par': 'Alex', 'coche': false, 'rayon': rayon});
          }
          return relayer(serveur, r);
        }),
        today: DateTime(2026, 9, 27, 10),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('onglet-courses'));
    await tester.pumpAndSettle();
  }

  Future<void> ajouter(WidgetTester tester, String nom) async {
    await tester.tap(find.bySemanticsIdentifier('courses-ajout'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), nom);
    await tester.tap(find.bySemanticsIdentifier('courses-ajouter'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  for (final (cas, rayon, coupe) in [('at the very end', null, false), ('in its aisle', 'Épicerie', false), ('at the very end while offline', null, true)]) {
    testWidgets('an item added by hand is brought into view, $cas', (tester) async {
      await ouvrir(tester, rayon: rayon, coupe: coupe);
      await ajouter(tester, 'piles');
      expect(find.text('piles').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a message about the item just ticked never covers « Ajouter »', (tester) async {
    await ouvrir(tester, hauteur: 1400);
    await tester.tap(find.text('épinards frais'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.tap(find.bySemanticsIdentifier('courses-ajout'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Ajouter').hitTestable(), findsOneWidget);
    await tester.pumpAndSettle();
  });
}
