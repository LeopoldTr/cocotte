import 'dart:io';

import 'package:batch_cooking/core/ui.dart';
import 'package:flutter_test/flutter_test.dart';

// Chaque id: visé par un flow de maestro/ existe dans lib/ : un renommage casse ce test, pas l'E2E sur l'émulateur.
void main() {
  // les identifiants de lib/, découpés autour de leur part interpolée (${…} ou $nom) ; les widgets partagés (ActionFeuille, ChoixMots, demander) les reçoivent par id:, idChamp: ou idAction:
  const texte = r"'((?:\$\{[^}]*\}|[^'])*)'";
  List<List<String>> identifiants() => [
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')))
      for (final ligne in f.readAsLinesSync())
        for (final m in [
          if (ligne.contains('identifier:')) ...RegExp(texte).allMatches(ligne.substring(ligne.indexOf('identifier:'))),
          ...RegExp(r'\b(?:id|idChamp|idAction): ' + texte).allMatches(ligne),
        ])
          m[1]!.split(RegExp(r'\$\{[^}]*\}|\$\w+')),
  ];

  // « article-carotte » tombe dans article-${…} ; une regex de flow (« repas-.* ») accepte un exemple de repas-${…}-${…}
  bool pose(String id, List<String> morceaux) =>
      RegExp('^${morceaux.map(RegExp.escape).join('.+')}\$').hasMatch(id) || RegExp('^$id\$').hasMatch(morceaux.join('x'));

  test('chaque id: des flows Maestro est posé par un Semantics(identifier:) de lib/', () {
    final connus = identifiants();
    final vises = {
      for (final f in Directory('maestro').listSync().whereType<File>().where((f) => f.path.endsWith('.yaml')))
        for (final m in RegExp(r'\bid: "([^"]+)"').allMatches(f.readAsStringSync())) m[1]!.replaceAll(r'\\', r'\'),
    };
    expect(vises, isNotEmpty);
    expect([for (final id in vises) if (!connus.any((c) => pose(id, c))) id], isEmpty, reason: 'id: visés par app/maestro sans Semantics(identifier:) dans app/lib');
  });

  // Flutter 3.47 ne renvoie pas à Android un nœud dont seul l'identifier change : sans clé, une ligne réutilisée garde l'ancien resource-id
  test('un identifier variable recrée son nœud avec key: ValueKey', () {
    final sansCle = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')))
        for (final (i, ligne) in f.readAsLinesSync().indexed)
          if (RegExp(r"identifier: '[^']*\$|identifier: \w+ [<>=!]").hasMatch(ligne) && !f.readAsLinesSync()[i - 1].contains('ValueKey(')) '${f.path}:${i + 1}',
    ];
    expect(sansCle, isEmpty);
  });

  test('repere donne la part variable des identifiants visés par les flows', () {
    expect(repere('Oignon jaune'), 'oignon-jaune');
    expect(repere("pomme d'api"), 'pomme-d-api');
    expect(repere('Camille'), 'camille');
  });
}
