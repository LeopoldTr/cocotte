import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/foyer.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';
import 'planning_test.dart' show semaineFamille;

void main() {
  testWidgets('a validated week says which allergen or which dish served too late the check found, and nothing about its other errors', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    const texte = 'arachides : «\u00a0cacahuètes\u00a0» à l\'étape 2 (Poulet rôti et légumes) — Inès';
    const tard = 'Poulet rôti et légumes : servi jeudi mais ne tient que 3 j et ne se congèle pas';
    final famille = semaineFamille();
    final semaine = {
      ...famille,
      'rapport': {
        ...famille['rapport'] as Map<String, Object?>,
        'errors': [
          {'code': 'allergene', 'bloquante': true, 'texte': texte},
          {'code': 'conservation', 'bloquante': true, 'texte': tard},
          {'code': 'budget', 'bloquante': false, 'texte': 'trop cher'},
        ],
      },
    };
    final client = MockClient(
      (request) async => switch ('${request.method} ${request.url.path}') {
        'GET /moi' => json(moiFixture()),
        'GET /recettes' || 'GET /catalogue' => json(<Object>[]),
        'GET /semaines/2026-W40' => json(semaine),
        final r when r.startsWith('GET /semaines/') => json(semaineVide(request.url.pathSegments[1])),
        _ => json({
          'erreurs': ['introuvable'],
        }, 404),
      },
    );
    await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(find.text(texte), findsOneWidget);
    expect(find.text(tard), findsOneWidget);
    expect(find.text('trop cher'), findsNothing);
  });
}
