// Les pièces communes : choisir un mot, l'assiette d'une personne, le grand champ et la confirmation.
import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/assiette.dart';
import 'package:batch_cooking/core/cocotte.dart';
import 'package:batch_cooking/core/grand_champ.dart';
import 'package:batch_cooking/core/mots.dart';
import 'package:batch_cooking/core/state.dart';
import 'package:batch_cooking/core/theme.dart';
import 'package:batch_cooking/core/ui.dart';
import 'package:batch_cooking/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures/goldens.dart';
import 'fixtures/serveur.dart' show accessible;

Map<String, Object?> _plat(String id, {List<String> allergenes = const [], List<String> inconnus = const []}) => {
  'id': id,
  'nom': id,
  'ingredients': <Map<String, Object?>>[
    {'nom': 'riz thaï', 'qte': 300, 'unite': 'g'},
  ],
  'etiquettes': {'allergenes': allergenes, 'inconnus': inconnus, 'vegetarien': false, 'vegetalien': false, 'sans_porc': true},
};

Future<void> _poser(WidgetTester tester, Widget enfant) async {
  final s = AppState(Api(), espace: 'e', onLogout: () {}, today: DateTime(2026, 9, 26))..icones = {'riz thaï': 'quinoa'};
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('fr'),
      localizationsDelegates: const [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
      supportedLocales: AppLocalizations.supportedLocales,
      theme: theme(tester.platformDispatcher.platformBrightness),
      builder: (_, child) => AppScope(state: s, child: child!),
      home: enfant,
    ),
  );
  await tester.pumpAndSettle();
  await chargerImages(tester);
}

Widget _mots(Set<String> choisis, void Function(String) choisir) => Scaffold(
  body: Builder(
    builder: (context) => ColoredBox(
      color: Teinte.pois.de(context),
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ChoixMots<String>([for (final m in ['Peu importe', 'Végétarien', 'Végétalien']) (valeur: m, texte: m, id: repere(m), lu: null)], choisis: choisis, onChoisir: choisir),
          LienSouligne('Noter la dépense', onTap: () {}),
          const Align(alignment: Alignment.centerLeft, child: Mention('arachides, pas pour Lina')),
          const SizedBox(height: 12),
          const Wrap(
            spacing: 12,
            children: [
              Assiette(liseret: Email.cobalt, largeur: 96, contenu: IngredientsDessines(['quinoa'])),
              Assiette(liseret: Email.sapin, largeur: 96, enfant: true, contenu: IngredientsDessines(['quinoa'])),
              Assiette.libre(largeur: 96),
            ],
          ),
        ],
      ),
    ),
  ),
);

void main() {
  preparerGoldens('pieces_test.dart');

  for (final (nom, sombre, texte) in [('pieces', false, 1.0), ('pieces-sombre', true, 1.0), ('pieces-200', false, 2.0)]) {
    testWidgets('golden : $nom', (tester) async {
      ecran(tester, const Size(360, 460), sombre: sombre, texte: texte);
      await _poser(tester, _mots({'Végétarien'}, (_) {}));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nom.png'));
      await accessible(tester);
    });
  }

  testWidgets('un mot se choisit et TalkBack lit lequel est retenu', (tester) async {
    ecran(tester, const Size(360, 460));
    String? choisi;
    await _poser(tester, _mots({'Végétarien'}, (m) => choisi = m));
    expect(tester.getSemantics(find.byKey(const ValueKey('végétarien'))), isSemantics(label: 'Végétarien', isChecked: true, isInMutuallyExclusiveGroup: true, hasTapAction: true));
    expect(tester.getSemantics(find.byKey(const ValueKey('végétalien'))), isSemantics(isChecked: false));
    await tester.tap(find.byKey(const ValueKey('végétalien')));
    expect(choisi, 'Végétalien');
  });

  for (final (nom, taille, texte) in [('confirmer', const Size(360, 640), 1.0), ('confirmer-200', const Size(360, 640), 2.0)]) {
    testWidgets('golden : $nom', (tester) async {
      ecran(tester, taille, texte: texte);
      bool? reponse;
      await _poser(
        tester,
        Scaffold(body: Builder(builder: (context) => TextButton(onPressed: () async => reponse = await confirmer(context, titre: 'Supprimer «\u00a0Chez nous\u00a0»\u00a0?', texte: 'Les menus, les listes et les recettes du foyer sont effacés pour tout le monde.', action: 'Supprimer'), child: const Text('ouvrir')))),
      );
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nom.png'));
      await tester.tap(find.text('Supprimer'));
      await tester.pumpAndSettle();
      expect(reponse, isTrue);
    });
  }

  for (final (nom, texte) in [('question', 1.0), ('question-200', 2.0)]) {
    testWidgets('golden : $nom, et une réponse vide se refuse', (tester) async {
      ecran(tester, const Size(360, 640), texte: texte);
      String? nomChoisi;
      await _poser(
        tester,
        Scaffold(body: Builder(builder: (context) => TextButton(onPressed: () async => nomChoisi = await demander(context, titre: 'Comment s\'appelle ton foyer\u00a0?', label: 'Nom du foyer', action: 'Enregistrer', valeur: 'Chez nous'), child: const Text('ouvrir')))),
      );
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$nom.png'));
      await tester.enterText(find.byType(TextField), '  ');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(find.text('Il manque la réponse.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), ' Chez Lou ');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(nomChoisi, 'Chez Lou');
    });
  }

  test('une assiette ne montre jamais un plat que la personne évite', () {
    final s = AppState(Api(), espace: 'e', onLogout: () {}, today: DateTime(2026, 9, 26))
      ..recettes = [
        _plat('satay', allergenes: ['arachides']),
        _plat('mystere', inconnus: ['sauce']),
        _plat('dahl'),
      ];
    final lina = <String, dynamic>{
      'id': 1,
      'profil': {'allergenes': ['arachides']},
    };
    for (var place = 0; place < 4; place++) {
      expect(platPour(s, lina, place), 'dahl');
    }
    s.recettes = [_plat('satay', allergenes: ['arachides'])];
    expect(platPour(s, lina, 0), isNull);
  });
}
