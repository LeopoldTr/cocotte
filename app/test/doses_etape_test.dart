import 'package:batch_cooking/cuisine/doses_etape.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/cuisine.dart';
import 'fixtures/etapes.dart';

// Une dose affichée en grand se croit : au moindre doute la cocotte n'en montre aucune, le texte de l'étape suffit.
void main() {
  final lentilles = ingredient('lentilles corail');
  List<(String, String)> lire(List<Object> geste, {num facteur = 1}) => [for (final d in dosesDe(etape([geste]), facteur, const {})) (d.quantite, d.nom)];

  test('a quantity goes with the ingredient named right after it, scaled to the portions', () {
    expect(lire(['Verser ', dose(300, 'g'), ' de ', lentilles, ' et ', dose(400, 'ml'), " d'", ingredient('eau'), '.'], facteur: 1.5), [('450 g', 'lentilles corail'), ('600 ml', 'eau')]);
  });

  test('one quantity whose name is not known, and no dose is shown at all', () {
    expect(lire(['Verser ', dose(300, 'g'), ' de ', lentilles, ' et ', dose(5, 'g'), ' de levure.']), isEmpty);
    expect(lire(['Verser ', dose(300, 'g'), ' du mélange, puis les ', lentilles, '.']), isEmpty);
  });

  test('an ingredient named without a quantity stays in the list, by its name alone', () {
    expect(lire(['Verser ', dose(300, 'g'), ' de ', lentilles, ', ajouter ', ingredient('ail', "l'ail"), '.']), [('300 g', 'lentilles corail'), ('', "l'ail")]);
  });

  test('a number written in the sentence does not follow the portions: shown only when nothing is scaled', () {
    final geste = ['Verser ', dose(300, 'g'), ' de ', lentilles, ' et 2 ', ingredient('oignon jaune', 'oignons'), '.'];
    expect(lire(geste).last, ('2', 'oignons'));
    expect(lire(geste, facteur: 1.5).last, ('', 'oignons'));
  });

  test('without any quantity, the pot shows drawings instead of doses', () {
    expect(lire(['Couper ', lentilles, '.']), isEmpty);
  });
}
