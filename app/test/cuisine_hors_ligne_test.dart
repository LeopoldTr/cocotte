// Les étapes cochées sans réseau : chacune part une fois, dans l'ordre, et aucune ne se perd.
import 'dart:async';
import 'dart:convert';

import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/etapes.dart';
import 'fixtures/serveur.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  final today = DateTime(2026, 9, 26);
  List<Json> session() => [
    for (final (plat, texte) in [('dinde', 'Couper.'), ('dinde', 'Cuire.'), ('salade', 'Laver.'), ('salade', 'Servir.')])
      etape([
        [texte],
      ], pour: [plat]),
  ];
  Json op(int etape, bool fait) => {'semaine': '2026-W40', 'etape': etape, 'body': {'fait': fait}};
  void enFile(List<Json> ops) => SharedPreferences.setMockInitialValues({'cuisine-attente': jsonEncode(ops)});

  Future<List<Object?>> file() async {
    final prefs = await SharedPreferences.getInstance();
    final cle = prefs.getKeys().where((c) => c.endsWith('cuisine-attente')).firstOrNull;
    return cle == null ? [] : jsonDecode(prefs.getString(cle)!) as List;
  }

  // [parties] : « étape fait » dans l'ordre ; [repondre] peut retarder, refuser ou couper
  Future<void> cuisiner(WidgetTester tester, List<String> parties, Future<http.Response?> Function(String etape) repondre) async {
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.reset);
    final serveur = fakeServer([], withWeek: true, today: today, orchestree: session());
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async {
          if (r.method != 'PATCH') return relayer(serveur, r);
          final autre = await repondre(r.url.pathSegments.last);
          if (autre != null) return autre;
          parties.add('${r.url.pathSegments.last} ${(jsonDecode(r.body) as Json)['fait']}');
          return relayer(serveur, r);
        }),
        today: today,
      ),
    );
    await tester.pumpAndSettle();
    await ouvrirSession(tester);
  }

  Future<void> voirEtape(WidgetTester tester, int n) async {
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).last)).clearSnackBars();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('etape-point-$n')));
    await tester.pumpAndSettle();
  }

  testWidgets('trying again while the waiting steps are leaving sends each one once', (tester) async {
    enFile([op(1, true), op(3, true)]);
    final parties = <String>[];
    var coupe = true;
    await cuisiner(tester, parties, (_) async {
      if (coupe) throw http.ClientException('hors ligne');
      await Future<void>.delayed(const Duration(seconds: 1));
      return null;
    });
    await voirEtape(tester, 1);
    coupe = false;
    await tester.tap(find.text('Réessayer'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Réessayer'));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(parties, ['1 true', '3 true']);
    expect(await file(), isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a waiting step the server refuses is said and does not hold back the next ones', (tester) async {
    enFile([op(1, true), op(3, true)]);
    final parties = <String>[];
    await cuisiner(tester, parties, (e) async => e == '1' ? json({'erreurs': ['Étape introuvable.']}, 404) : null);
    expect(parties, ['3 true']);
    expect(await file(), isEmpty);
    expect(find.text('Étape introuvable.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a step done while a proxy answers for a stopped API is kept, then sent', (tester) async {
    final parties = <String>[];
    var arretee = true;
    await cuisiner(tester, parties, (_) async => arretee ? http.Response('404 page not found', 404) : null);
    await tester.tap(find.text('Fait, suivante'));
    await tester.pumpAndSettle();
    expect(await file(), hasLength(1));
    arretee = false;
    // la page relit l'avancée toutes les 8 s : ce qui attend part avec
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(parties, ['1 true']);
    expect(await file(), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a step undone once the network is back stays undone', (tester) async {
    final parties = <String>[];
    var coupe = true;
    await cuisiner(tester, parties, (_) async => coupe ? throw http.ClientException('hors ligne') : null);
    await tester.tap(find.text('Fait, suivante'));
    await tester.pumpAndSettle();
    await voirEtape(tester, 1);
    coupe = false;
    await tester.tap(find.bySemanticsIdentifier('etape-defaire'));
    await tester.pumpAndSettle();
    expect(parties.last, '1 false');
    expect(await file(), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  Future<void> fermer(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('closing the kitchen does not hold back the steps still waiting, and opening it again sends none twice', (tester) async {
    final parties = <String>[];
    await cuisiner(tester, parties, (_) async {
      await Future<void>.delayed(const Duration(seconds: 3));
      return null;
    });
    await tester.tap(find.text('Fait, suivante'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Fait, suivante'));
    await tester.pump(const Duration(milliseconds: 300));
    await fermer(tester);
    expect(parties, isEmpty);
    await tester.tap(find.byWidgetPredicate((w) => w is FilledButton && w.child is Text && const ['Commencer', 'Reprendre'].contains((w.child! as Text).data)));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 3));
    await fermer(tester);
    await tester.pump(const Duration(seconds: 10));
    expect(parties, ['1 true', '2 true']);
    expect(await file(), isEmpty);
    // Semaine a relu ce qui est parti après la fermeture
    expect(find.text('Reprendre'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a network that never answers is a cut: the step waits, then everything leaves in order', (tester) async {
    final parties = <String>[];
    var muet = true;
    await cuisiner(tester, parties, (_) => muet ? Completer<http.Response?>().future : Future.value());
    await tester.tap(find.text('Fait, suivante'));
    await tester.pump(const Duration(seconds: 11));
    await voirEtape(tester, 1);
    expect(find.text('Réessayer'), findsOneWidget);
    await voirEtape(tester, 2);
    await tester.tap(find.text('Fait, suivante'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(await file(), hasLength(2));
    muet = false;
    await tester.pump(const Duration(seconds: 20));
    await tester.pump(const Duration(seconds: 1));
    expect(parties, ['1 true', '2 true']);
    expect(await file(), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a step on its way when the kitchen is closed is not sent again', (tester) async {
    enFile([op(1, true)]);
    final parties = <String>[];
    var lent = false;
    await cuisiner(tester, parties, (_) async {
      if (!lent) throw http.ClientException('hors ligne');
      await Future<void>.delayed(const Duration(seconds: 1));
      return null;
    });
    await voirEtape(tester, 1);
    lent = true;
    await tester.tap(find.text('Réessayer'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    expect(parties, ['1 true']);
    expect(await file(), isEmpty);
  });
}
