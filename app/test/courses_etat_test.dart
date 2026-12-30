import 'dart:convert';

import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/ui.dart';
import 'package:batch_cooking/courses/entete.dart';
import 'package:batch_cooking/courses/ligne.dart';
import 'package:batch_cooking/courses/rayon.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/courses.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

// La séquence du téléphone (build 153) : tout acheté, puis coche/décoche sur plusieurs rayons et bascules par rayon / par recette.
const _rayons = ['Épicerie', 'Fruits et légumes', 'Crèmerie', 'Boucherie', 'Frais'];

Json _article(int i) => {
  'nom': 'article $i',
  'rayon': _rayons[i % _rayons.length],
  'besoin': '1 kg',
  'achat': '1 kg',
  'surplus': false,
  'cout': i + 1,
  'verifier': <String>[],
  'recettes': [
    {'recette': i.isEven ? 'Gratin' : 'Chili', 'quantite': '1 kg'},
  ],
};

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  // tout est coché au départ ; le serveur garde les coches et répond avec un peu de latence, comme le vrai
  Future<void> ouvrir(WidgetTester tester, {required int nb, double haut = 2400}) async {
    tester.view.physicalSize = Size(1080, haut);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final courses = [for (var i = 0; i < nb; i++) _article(i)];
    final placard = [
      {
        'nom': 'huile',
        'rayon': 'Épicerie',
        'quantite': '2 c. à s.',
        'achat': '1 l',
        'cout': 5.62,
        'acheter': true,
        'verifier': <String>[],
        'recettes': [
          {'recette': 'Gratin', 'quantite': '2 c. à s.'},
        ],
      },
    ];
    final cochees = <String, Json>{
      for (final a in [...courses, ...placard]) a['nom'] as String: {'nom': a['nom'], 'achat': a['achat'], 'par': 'Alex', 'acheter': a['acheter'] ?? false, 'a_jour': true},
    };
    Json semaine() => {
      ...semaineAvecCourses(),
      'cochees': cochees.values.toList(),
      'rapport': {
        'paid': courses.fold<num>(0, (s, c) => s + (c['cout'] as num)),
        'courses': courses,
        'placard': placard,
        'repartition': <Object>[],
      },
    };
    final serveur = fakeServer([]);
    await tester.pumpWidget(
      BatchApp(
        client: MockClient((r) async {
          final route = '${r.method} ${r.url.path}';
          if (route == 'GET /recettes') return json([recette, satay]);
          if (route == 'GET /semaines/2026-W40') return json(semaine());
          if (route.startsWith('PUT /semaines/2026-W40/courses/')) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            final nom = Uri.decodeComponent(r.url.pathSegments.last);
            final body = jsonDecode(r.body) as Json;
            final p = placard.where((x) => x['nom'] == nom).firstOrNull;
            if (p != null && body['acheter'] != null) p['acheter'] = body['acheter'];
            final achat = [...courses, ...placard].firstWhere((a) => a['nom'] == nom)['achat'];
            if (body['coche'] == true) {
              cochees[nom] = {'nom': nom, 'achat': achat, 'par': 'Alex', 'acheter': p?['acheter'] ?? false, 'a_jour': true};
            } else {
              cochees.remove(nom);
            }
            return json({'nom': nom, 'coche': body['coche'] == true, 'achat': achat, 'acheter': p?['acheter'] ?? false, 'par': 'Alex'});
          }
          return relayer(serveur, r);
        }),
        today: DateTime(2026, 9, 26),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Courses').last);
    await tester.pumpAndSettle();
  }

  Finder liste() => find.descendant(of: find.byType(RefreshIndicator), matching: find.byType(Scrollable)).first;

  Future<void> enHaut(WidgetTester tester) async {
    tester.state<ScrollableState>(liste()).position.jumpTo(0);
    await tester.pumpAndSettle();
  }

  Future<void> basculer(WidgetTester tester, String vue) async {
    await enHaut(tester);
    await tester.tap(find.bySemanticsIdentifier(vue == 'par recette' ? 'vue-recette' : 'vue-rayon'));
    await tester.pumpAndSettle();
  }

  // descend la liste jusqu'à pouvoir toucher [f]
  Future<void> voir(WidgetTester tester, Finder f) async {
    for (var i = 0; i < 40 && f.hitTestable().evaluate().isEmpty; i++) {
      await tester.drag(liste(), const Offset(0, -150));
      await tester.pumpAndSettle();
    }
  }

  // décoche parmi ce qui est pris dans son rayon (déplié, défilé jusqu'à l'article), comme sur le téléphone
  Future<void> decocher(WidgetTester tester, String nom) async {
    await enHaut(tester);
    final rayon = nom == 'huile' ? 'Épicerie' : _rayons[int.parse(nom.split(' ').last) % _rayons.length];
    final pris = find.bySemanticsIdentifier('pris-${repere(rayon)}');
    await voir(tester, pris);
    if (find.text(nom).evaluate().isEmpty) {
      await tester.tap(pris);
      await tester.pumpAndSettle();
    }
    await voir(tester, find.text(nom));
    await tester.tap(find.text(nom).hitTestable().last);
    await tester.pumpAndSettle();
  }

  const decoches = ['article 0', 'article 1', 'article 2', 'article 3', 'article 4', 'article 5', 'article 6', 'article 7', 'article 8', 'article 9', 'article 10', 'huile'];

  testWidgets('re-ticking every line while scrolled down, then switching views, never leaves an empty list', (tester) async {
    await ouvrir(tester, nb: 30);
    for (final n in decoches) {
      await decocher(tester, n);
    }
    await basculer(tester, 'par recette');
    await basculer(tester, 'par rayon');
    // un peu descendu : les premiers rayons sont sortis par le haut, on recoche ce qu'on voit en remontant
    await enHaut(tester);
    await tester.drag(liste(), const Offset(0, -250));
    await tester.pumpAndSettle();
    final restants = [...decoches];
    bool visible(String n) => find.text(n).hitTestable().evaluate().isNotEmpty;

    // l'écran montre toujours de la liste (l'en-tête, une ligne ou ce qui est pris), jamais un vide
    final contenu = find.byWidgetPredicate((w) => w is EnteteCourses || w is DessinsADeplier || w is LigneArticle);
    // ce qu'on voit, sinon on change de vue, sinon on remonte un peu
    var vue = 'par rayon';
    var bascule = false;
    for (var i = 0; i < 80 && restants.isNotEmpty; i++) {
      final n = restants.where(visible).firstOrNull;
      if (n == null && !bascule) {
        vue = vue == 'par rayon' ? 'par recette' : 'par rayon';
        await basculer(tester, vue);
        bascule = true;
      } else if (n == null) {
        await tester.drag(liste(), const Offset(0, 100));
        bascule = false;
      } else {
        bascule = false;
        await tester.tap(find.text(n).hitTestable().first);
        restants.remove(n);
      }
      await tester.pumpAndSettle();
      expect(contenu.hitTestable(), findsWidgets, reason: '$vue après $n');
    }
    expect(restants, isEmpty);
    await enHaut(tester);
    expect(find.text('Tout est\ndans le panier'), findsOneWidget);

    for (final vue in ['par recette', 'par rayon', 'par recette']) {
      await basculer(tester, vue);
      expect(contenu.hitTestable(), findsWidgets, reason: vue);
    }
  });

  testWidgets('aisles keep a fixed shop order whatever is ticked, and the price is what is left to buy', (tester) async {
    await ouvrir(tester, nb: 30, haut: 6000);
    for (final n in ['article 0', 'article 1', 'huile', 'article 3']) {
      await decocher(tester, n);
    }
    await enHaut(tester);
    // tous les rayons, même ceux où tout est pris : ils gardent leur place
    List<String> rayons() => [for (final e in find.byType(BandeRayon, skipOffstage: false).evaluate()) (e.widget as BandeRayon).titre];
    const ordre = ['Fruits et légumes', 'Boucherie', 'Crèmerie', 'Frais', 'Épicerie'];
    // article 0 (1 €) + article 1 (2 €) + article 3 (4 €) + huile (5,62 €)
    expect(find.text('12,62\u00a0€ environ, 27 sur 31 dans le panier'), findsOneWidget);
    expect(rayons(), ordre);

    // cocher le premier article d'Épicerie ne fait plus passer le rayon après les autres
    await tester.tap(find.text('article 0'));
    await tester.pumpAndSettle();
    expect(find.text('11,62\u00a0€ environ, 28 sur 31 dans le panier'), findsOneWidget);
    expect(rayons(), ordre);
    await tester.tap(find.text('article 1'));
    await tester.pumpAndSettle();
    expect(find.text('9,62\u00a0€ environ, 29 sur 31 dans le panier'), findsOneWidget);
    expect(rayons(), ordre);
  });

  testWidgets('unticking a cupboard line never flashes the cupboard band nor an offline hint while the server answers', (tester) async {
    await ouvrir(tester, nb: 3);
    await ouvrirPris(tester, 'Épicerie');
    await tester.tap(find.text('huile'));
    // la requête est partie, le serveur n'a pas encore répondu
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('Dans ton placard\u00a0?'), findsNothing);
    expect(find.text('5,62\u00a0€ environ, 3 sur 4 dans le panier'), findsOneWidget);
    expect(find.text('sera envoyé'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Dans ton placard\u00a0?'), findsNothing);
    expect(find.text('5,62\u00a0€ environ, 3 sur 4 dans le panier'), findsOneWidget);

    // le recocher, dernier de son rayon : pas d'« hors ligne » le temps de la requête non plus
    await tester.tap(find.text('huile').first);
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('sera envoyé'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Tout est\ndans le panier'), findsOneWidget);
  });
}
