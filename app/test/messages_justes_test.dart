// Ce que l'app dit au bon moment : un plat déjà cuisiné, ce qui manque, une recherche vide, un message qui ne reste pas.
import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/ui.dart';
import 'package:batch_cooking/courses/achats.dart';
import 'package:batch_cooking/courses/article.dart';
import 'package:batch_cooking/cuisine/cuisine_page.dart';
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/courses.dart';
import 'fixtures/cuisine.dart';
import 'fixtures/etapes.dart';
import 'fixtures/goldens.dart';
import 'fixtures/plan.dart';
import 'fixtures/serveur.dart';

void main() {
  preparerGoldens('messages_justes_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  Finder id(String nom) => find.bySemanticsIdentifier(nom);

  Future<List<String>> choisir(WidgetTester tester, {List<String> cuisines = const []}) async {
    ecran(tester, const Size(411, 860));
    final appels = <String>[];
    final serveur = serveurPlan({...semaineAChoisir(choisis: {'dahl', 'chili'}), 'cuisines': cuisines});
    final client = MockClient((r) {
      appels.add('${r.method} ${r.url.path}');
      return relayer(serveur, r);
    });
    await tester.pumpWidget(BatchApp(client: client, today: DateTime(2026, 9, 26, 20)));
    await tester.pumpAndSettle();
    return appels;
  }

  testWidgets('a dish already cooked warns before leaving the week, and stays when kept', (tester) async {
    final appels = await choisir(tester, cuisines: ['dahl']);
    await ouvrirFeuille(tester, 'Dahl de lentilles corail');
    await tester.tap(id('retirer'));
    await tester.pumpAndSettle();
    expect(find.text('Dahl de lentilles corail est déjà cuisiné'), findsOneWidget);
    await tester.tap(id('garder'));
    await tester.pumpAndSettle();
    expect(appels.where((a) => a.startsWith('PUT')), isEmpty);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a dish not cooked yet leaves at once, and can come back', (tester) async {
    final appels = await choisir(tester);
    await ouvrirFeuille(tester, 'Dahl de lentilles corail');
    await tester.tap(id('retirer'));
    await tester.pumpAndSettle();
    expect(id('garder'), findsNothing);
    expect(appels.where((a) => a.startsWith('PUT')), isNotEmpty);
  });

  testWidgets('a search that finds nothing says so', (tester) async {
    await choisir(tester);
    await toutesNosRecettes(tester);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('Rien au nom de'), findsOneWidget);
  });

  testWidgets('a message does not follow to another week', (tester) async {
    await choisir(tester);
    ScaffoldMessenger.of(tester.element(find.byType(NavigationBar))).showSnackBar(snack('Dahl retirée', annuler: () {}));
    await tester.pumpAndSettle();
    expect(find.text('Dahl retirée'), findsOneWidget);
    await tester.tap(id('semaine-precedente'));
    await tester.pumpAndSettle();
    expect(find.text('Dahl retirée'), findsNothing);
  });

  testWidgets('a message never covers the assistant button at the end of the list', (tester) async {
    await choisir(tester);
    await tester.drag(find.byType(RefreshIndicator), const Offset(0, -5000));
    await tester.pumpAndSettle();
    ScaffoldMessenger.of(tester.element(find.byType(NavigationBar))).showSnackBar(snack('Dahl retirée', annuler: () {}));
    await tester.pumpAndSettle();
    final message = tester.getRect(find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first);
    expect(tester.getRect(id('idees-assistant')).bottom, lessThanOrEqualTo(message.top));
  });

  for (final taille in const [Size(360, 740), Size(411, 860)]) {
    testWidgets('a message never covers the timers of a long step, ${taille.width.round()} wide', (tester) async {
      ecran(tester, taille);
      final etapes = [
        etape([
          <Object>['Éplucher les carottes et les couper en rondelles de 5 mm.'],
          <Object>['Chauffer l\'huile dans la cocotte, ajouter les carottes et le sel, puis laisser dorer 5 min en remuant.'],
          <Object>['Couvrir d\'eau et laisser mijoter 20 min à feu doux.'],
          <Object>['Goûter, puis laisser réduire 5 min avant de répartir dans 4 boîtes et de laisser refroidir.'],
        ], pour: ['dahl'], min: 15, minuteurs: [5, 20]),
      ];
      await tester.pumpWidget(BatchApp(client: serveurCuisine(etapes: etapes, minuteurs: []), today: dimanche));
      await tester.pumpAndSettle();
      ouvrirCuisine(tester.element(find.byType(NavigationBar)));
      await tester.pumpAndSettle();
      // sur un petit écran, l'étape défile : à sa fin, les boutons restent libres
      await tester.drag(find.byType(PageView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      ScaffoldMessenger.of(tester.element(find.byType(CuisinePage))).showSnackBar(
        snack('Tu passes à Poulet aux poivrons et riz thaï', action: SnackBarAction(label: 'Rester', onPressed: () {}), dessus: 52),
      );
      await tester.pumpAndSettle();
      final message = tester.getRect(find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first);
      for (final m in ['minuteur-5', 'minuteur-20']) {
        expect(tester.getRect(id(m)).bottom, lessThanOrEqualTo(message.top), reason: m);
      }
      expect(tester.takeException(), isNull);
    });
  }

  test('an article bought in part shows what is missing, and is ticked for the whole', () {
    final week = coursesPleines(pris: const []);
    final liste = ListeCourses(
      week: {
        ...week,
        'cochees': [
          {'nom': 'filet de dinde', 'achat': '1 × 300 g', 'a_jour': false, 'manque': '2 × 300 g', 'manque_cout': 9.6},
        ],
      },
      enAttente: const {},
      horsLigne: false,
      moi: null,
    );
    final Json c = liste.articles.firstWhere((c) => c['nom'] == 'filet de dinde');
    expect((aPrendre(c), achatDe(c), c['cout']), ('2 × 300 g', '3 × 300 g', 9.6));
    expect((liste.etat(c).coche, liste.etat(c).diff), (false, '3 × 300 g en tout, 1 × 300 g déjà pris'));
    expect(listeAPartager([c], const [], const [], rayon: (r) => r), contains('filet de dinde (2 × 300 g)'));
  });
}
