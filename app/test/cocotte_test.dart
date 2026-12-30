// La cocotte dans tous ses états, la barre du bas et les boutons : des goldens, puis les règles qu'une image ne montre pas.
import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/barre.dart';
import 'package:batch_cooking/core/cocotte.dart';
import 'package:batch_cooking/core/doses.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/core/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures/goldens.dart';

// une fausse photo : des disques de couleur, pour voir qu'elle remplit le rond
class _Photo extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPaint(Paint()..color = const Color(0xFFD98A1F));
    for (var i = 0; i < 60; i++) {
      canvas.drawCircle(Offset(size.width * ((i * 37) % 100) / 100, size.height * ((i * 61) % 100) / 100), size.width * .05, Paint()..color = i.isEven ? const Color(0xFF3E6B2A) : const Color(0xFFF2B84B));
    }
  }

  @override
  bool shouldRepaint(_Photo old) => false;
}

const _doses = <Dose>[
  (quantite: '450 g', nom: 'lentilles corail', icone: 'brown-lentils'),
  (quantite: '450 g', nom: 'tomate en dés', icone: 'carrot'),
  (quantite: '600 ml', nom: 'lait de coco', icone: null),
  (quantite: '2', nom: 'oignons jaunes émincés finement', icone: 'yellow-onion'),
];

Future<void> _poser(WidgetTester tester, Widget enfant, {Size taille = const Size(360, 420), Brightness clarte = Brightness.light, double texte = 1}) async {
  tester.view.physicalSize = taille * 2;
  tester.view.devicePixelRatio = 2;
  tester.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final s = AppState(Api(), espace: 'e', onLogout: () {}, today: DateTime(2026, 9, 26))
    ..recettes = [
      {
        'id': 'r1',
        'nom': 'Poulet aux poivrons',
        'ingredients': [
          {'nom': 'sel', 'qte': 5, 'unite': 'g'},
          {'nom': 'riz thaï', 'qte': 450, 'unite': 'g'},
          {'nom': 'poivron rouge', 'qte': 900, 'unite': 'g'},
          {'nom': 'blanc de poulet', 'qte': 750, 'unite': 'g'},
          {'nom': 'épice inconnue', 'qte': 2000, 'unite': 'g'},
        ],
      },
    ]
    ..icones = {'riz thaï': 'quinoa', 'poivron rouge': 'red-bell-pepper', 'blanc de poulet': 'chicken-breast-raw', 'sel': 'black-peppercorns'};
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme(clarte),
      home: AppScope(state: s, child: Scaffold(body: enfant)),
    ),
  );
  await tester.pumpAndSettle();
  await chargerImages(tester);
}

void main() {
  preparerGoldens('cocotte_test.dart');

  final etats = Builder(
    builder: (context) => ColoredBox(
      color: Teinte.ciel.de(context),
      child: Wrap(
        children: [
          Cocotte(email: Email.framboise, largeur: 180, contenu: CustomPaint(painter: _Photo())),
          const CocotteRecette('r1', largeur: 180, angle: 16),
          const Cocotte.fermee(email: Email.rose, largeur: 180),
          const Cocotte(email: Email.cobalt, largeur: 180),
          for (final e in Email.values) Cocotte.fermee(email: e, largeur: 70, angle: 20),
        ],
      ),
    ),
  );

  for (final clarte in Brightness.values) {
    final suffixe = clarte == Brightness.dark ? '-sombre' : '';
    testWidgets('golden: the pot open with a photo, with drawn ingredients, with its lid on and empty$suffixe', (tester) async {
      await _poser(tester, etats, clarte: clarte);
      await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/cocotte$suffixe.png'));
    });

    testWidgets('golden: three doses sit in the pot$suffixe', (tester) async {
      await _poser(tester, Center(child: OverflowBox(maxWidth: 530, child: CocotteDoses(_doses.sublist(0, 3), email: Email.framboise, largeur: 530))), clarte: clarte, taille: const Size(360, 460));
      await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/doses$suffixe.png'));
    });

    testWidgets('golden: buttons, titles and the bottom bar$suffixe', (tester) async {
      await _poser(
        tester,
        Builder(
          builder: (context) {
            final t = Theme.of(context).textTheme;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Text('Dimanche on cuisine', style: t.displayLarge),
                Text('Fruits et légumes', style: t.headlineSmall),
                Text('Demain midi', style: t.titleMedium),
                Text('Œufs à la coque, 12,50 € la portion', style: t.bodyLarge),
                FilledButton(onPressed: () {}, child: const Text('Créer notre foyer')),
                OutlinedButton(onPressed: () {}, child: const Text('Pas dans la liste')),
                TextButton(onPressed: () {}, child: const Text('Rejoindre un foyer')),
                ColoredBox(color: Limite.fond, child: Text('Frigo à finir mercredi soir', style: t.titleMedium?.copyWith(color: Limite.texte))),
                const Spacer(),
                for (final o in [Onglet.semaine, Onglet.courses, Onglet.foyer])
                  BarreOnglets(actif: o, restants: 10, onChoisir: (_) {}, noms: const {Onglet.semaine: 'Semaine', Onglet.courses: 'Courses', Onglet.recettes: 'Recettes', Onglet.foyer: 'Foyer'}),
              ],
            );
          },
        ),
        clarte: clarte,
        taille: const Size(360, 700),
      );
      await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/theme$suffixe.png'));
    });
  }

  testWidgets('golden: more than three doses are read leaning over the pot', (tester) async {
    await _poser(tester, const CocottePenchee(_doses, email: Email.framboise, hauteur: 520, dessous: Padding(padding: EdgeInsets.all(20), child: Text('Tout mélanger.', style: TextStyle(color: encre)))), taille: const Size(360, 520));
    await expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/doses-liste.png'));
  });

  testWidgets('leaning over the pot, nothing overflows on a small phone', (tester) async {
    await _poser(tester, SingleChildScrollView(child: CocottePenchee(_doses.sublist(0, 3), email: Email.framboise, hauteur: 640, dessous: const SizedBox())), taille: const Size(360, 640), texte: 2);
    expect(CocotteDoses.tiennent(tester.element(find.byType(CocottePenchee)), _doses.sublist(0, 3)), isFalse);
    expect(find.text('lentilles corail'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the drawn ingredients are the heaviest ones of the recipe that have a drawing', (tester) async {
    await _poser(tester, const CocotteRecette('r1', largeur: 200));
    final s = AppScope.of(tester.element(find.byType(CocotteRecette)));
    expect(ingredientsPrincipaux(s, s.recette('r1')), ['red-bell-pepper', 'chicken-breast-raw', 'quinoa', 'black-peppercorns']);
    expect(ingredientsPrincipaux(s, null), isEmpty);
  });

  test('a recipe always gets the same colours, spread over every pair, and never the deadline yellow', () {
    expect(couleursDe('r1'), couleursDe('r1'));
    // valeurs figées : changer la formule changerait la couleur de toutes les recettes déjà connues
    expect([for (final id in ['r1', 'dahl', '6f1c2f0e-6a0b-4d6f-9a53-0d3a1b2c4d5e']) couleursDe(id).email], [Email.cobalt, Email.sapin, Email.sapin]);
    expect({for (var i = 0; i < 200; i++) couleursDe('recette-$i')}.length, 7);
    for (final b in Brightness.values) {
      expect(couleurs(b).primaryContainer == Limite.fond || couleurs(b).tertiaryContainer == Limite.fond, isFalse);
    }
  });
}
