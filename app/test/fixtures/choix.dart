import 'package:batch_cooking/semaine/tuile_plat.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Les gestes de l'écran « On cuisine quoi ? »
Finder carte(String nom) => find.ancestor(of: find.text(nom), matching: find.byType(TuilePlat));

Future<void> _toucher(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

// le nom ou la cocotte d'un plat à choisir ouvre sa feuille : ce qu'il est, son soir, le remplacer, l'écarter
Future<void> ouvrirFeuille(WidgetTester tester, String nom) => _toucher(tester, find.descendant(of: carte(nom), matching: find.text(nom)));

Future<void> ouvrirFiche(WidgetTester tester, String nom) async {
  await ouvrirFeuille(tester, nom);
  await tester.tap(find.text('Voir la recette'));
  await tester.pumpAndSettle();
}

// le retour Android : une feuille haute ne laisse rien à toucher à côté
Future<void> fermerFeuille(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Future<void> remplacerPlat(WidgetTester tester, String nom) async {
  await ouvrirFeuille(tester, nom);
  await _toucher(tester, find.text('Remplacer ce plat'));
}

// « Toutes nos recettes » ferme la liste de Semaine. Quand aucune semaine ne tient, on choisit d'abord soi-même.
Future<void> toutesNosRecettes(WidgetTester tester) async {
  final seul = find.bySemanticsIdentifier('choisir-moi-meme');
  if (seul.evaluate().isNotEmpty) await _toucher(tester, seul);
  final lien = find.bySemanticsIdentifier('toutes-recettes');
  await tester.scrollUntilVisible(lien, 200, scrollable: find.descendant(of: find.byType(RefreshIndicator), matching: find.byType(Scrollable)).first);
  await _toucher(tester, lien);
}
