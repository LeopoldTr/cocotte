import 'package:flutter_test/flutter_test.dart';
import 'package:batch_cooking/cuisine/bande_recettes.dart';
import 'package:material_ui/material_ui.dart';

// Une étape telle que le serveur la structure : des gestes en jetons (texte, dose qui suit les portions, mesure qui reste telle quelle) et ses minuteurs.
Map<String, Object?> dose(num qte, String unite) => {'qte': qte, 'unite': unite};
Map<String, Object?> mesure(num valeur, String unite) => {'valeur': valeur, 'unite': unite};

Map<String, Object?> etape(List<List<Object>> gestes, {num min = 5, List<String>? pour, bool fait = false, List<int> minuteurs = const []}) {
  final structures = [
    for (final g in gestes) [for (final s in g) s is String ? <String, Object?>{'texte': s} : s as Map<String, Object?>],
  ];
  return {
    'texte': [for (final g in structures) g.map((s) => s['texte'] ?? '${s['qte'] ?? s['valeur']} ${s['unite']}').join()].join(' '),
    'min': min,
    'pour': ?pour,
    'fait': fait,
    'gestes': structures,
    'minuteurs': [for (final m in minuteurs) {'min': m}],
  };
}

// Ouvre la cuisine depuis la carte de la vue Semaine validée.
Future<void> ouvrirSession(WidgetTester tester) async {
  await tester.tap(find.byWidgetPredicate((w) => w is FilledButton && (w.child is Text) && ['Commencer', 'Reprendre', 'Start', 'Resume'].contains((w.child as Text).data)));
  await tester.pumpAndSettle();
}

// Change de recette depuis la rangée de cocottes, sous l'en-tête de la cuisine.
Future<void> choisirRecette(WidgetTester tester, String nom) async {
  await tester.tap(find.descendant(of: find.byType(BandeRecettes), matching: find.bySemanticsLabel(RegExp('^$nom,'))));
  await tester.pumpAndSettle();
}
