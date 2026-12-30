// Les feuilles et les pages autour de la semaine validée : un repas, le retirer, l'échanger, le remplacer, le congélateur, un jour, les avis.
import 'package:batch_cooking/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/goldens.dart';
import 'fixtures/plan.dart';
import 'fixtures/semaines.dart';
import 'fixtures/serveur.dart';

const _tel = Size(360, 800), _petit = Size(360, 640);

void main() {
  preparerGoldens('feuilles_golden_test.dart');

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'jeton': 'tok'});
    SharedPreferences.setMockInitialValues({});
  });

  final semaine = {
    ...semainePleine(),
    'restes': [
      {'nom': 'patate douce', 'quantite': '350 g', 'conseil': 'cette semaine'},
      {'nom': 'lentille', 'quantite': '520 g', 'conseil': 'au placard'},
    ],
  };
  final alternatives = [
    for (final (id, nom) in [('nouilles', 'Nouilles sautées au poulet'), ('ratatouille', 'Ratatouille et quinoa'), ('dahl', 'Dahl de lentilles corail')]) {...recette, 'id': id, 'nom': nom, if (id == 'dahl') 'avis_foyer': 'match'},
  ];

  Future<void> ouvrir(WidgetTester tester, {DateTime? quand}) async {
    await tester.pumpWidget(BatchApp(client: serveurPlan(semaine, {'GET /semaines/2026-W40/plan/plats/tajine': () => alternatives}), today: quand ?? DateTime(2026, 9, 29, 18, 40)));
    await tester.pumpAndSettle();
  }

  Future<void> toucher(WidgetTester tester, String id) async {
    final cible = find.bySemanticsIdentifier(id);
    if (cible.evaluate().isEmpty) await tester.scrollUntilVisible(cible, 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(cible.first);
    await tester.pumpAndSettle();
    await tester.tap(cible.first);
    await tester.pumpAndSettle();
  }

  Future<void> comparer(WidgetTester tester, String nom) async {
    final handle = tester.ensureSemantics();
    await chargerImages(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nom.png'));
    await accessible(tester);
    expect(tester.takeException(), isNull);
    handle.dispose();
  }

  for (final (nom, chemin) in [
    ('repas', ['jour-mercredi', 'options-mercredi-soir']),
    ('retirer', ['jour-mercredi', 'options-mercredi-soir', 'retirer-plat']),
    ('echanger', ['jour-mercredi', 'options-mercredi-soir', 'echanger-repas']),
    ('remplacer', ['jour-mercredi', 'options-mercredi-soir', 'remplacer-plat']),
    ('jour-soir-a-trois', ['jour-vendredi']),
    ('jour-mercredi', ['jour-mercredi']),
    ('jour-mange', ['jour-lundi']),
    ('jour-vide', ['jour-dimanche']),
    ('congelateur', ['congelateur']),
  ]) {
    for (final (suffixe, taille, sombre, texte, langue) in [
      ('', _tel, false, 1.0, 'fr'),
      ('-sombre', _petit, true, 1.0, 'fr'),
      ('-200', const Size(360, 1000), false, 2.0, 'fr'),
      ('-en', _petit, false, 1.0, 'en'),
    ]) {
      testWidgets('golden: $nom$suffixe', (tester) async {
        ecran(tester, taille, sombre: sombre, texte: texte, langue: langue);
        await ouvrir(tester);
        for (final id in chemin) {
          await toucher(tester, id);
        }
        await comparer(tester, 'feuille-$nom$suffixe');
      });
    }
  }
}
