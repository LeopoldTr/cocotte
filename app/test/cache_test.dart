import 'dart:convert';

import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/foyer.dart';
import 'fixtures/semaines.dart';

void main() {
  testWidgets('an offline cache from an older app version is ignored: no crash, nothing stale on screen', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    // la forme d'avant le numéro de version : sans numéro, recettes en liste, problèmes du contrôle en chaînes
    SharedPreferences.setMockInitialValues({
      'cache-reference': jsonEncode({
        'rayons': ['Rayon disparu'],
      }),
      'cache-recettes': jsonEncode([
        {
          ...recette,
          'alertes_nutrition': ['[nutrition] Dinde tomate : sel 3,2 g (max 2,5) par portion'],
        },
      ]),
      'cache': jsonEncode({
        'le': DateTime(2026, 9, 26, 10, 42).toIso8601String(),
        'me': moiFixture(),
        'semainePassee': null,
        'week': {
          ...semaineVide('2026-W40'),
          'apercu': {
            'cout': 9.8,
            'session_min': 40,
            'articles': 1,
            'erreurs': ['Dinde tomate : filet de dinde — Marie (végétarienne)'],
          },
        },
      }),
    });
    await tester.pumpWidget(BatchApp(client: MockClient((_) async => throw http.ClientException('hors ligne')), today: DateTime(2026, 9, 26)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // le bandeau hors ligne ne date pas de l'ancien cache (samedi 10 h 42), et sa semaine ne s'affiche pas
    expect(find.textContaining('10 h 42'), findsNothing);
    expect(find.textContaining('Marie'), findsNothing);
    expect(find.textContaining('Rayon disparu'), findsNothing);
  });
}
