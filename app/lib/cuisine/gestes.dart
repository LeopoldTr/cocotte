
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../recettes/doses.dart';

List<List<Json>> gestesDe(Json step) => [for (final g in step['gestes'] as List) List<Json>.from(g as List)];

// les quantités en gras, à l'échelle des portions cuisinées
List<TextSpan> avecQuantites(List<Json> geste, num facteur, TextStyle gras) => [
  for (final s in geste) TextSpan(text: segmentTexte(s, facteur), style: s.containsKey('texte') ? null : gras),
];

// l'étape d'une traite, pour une liste : les gestes se suivent comme ils étaient écrits, « ; » quand le précédent ne finit pas sa phrase
List<TextSpan> spansEtape(Json step, num facteur, TextStyle gras) {
  final spans = <TextSpan>[];
  for (final g in gestesDe(step)) {
    if (spans.isNotEmpty) spans.add(TextSpan(text: spans.last.text!.endsWith('.') ? ' ' : ' ; '));
    spans.addAll(avecQuantites(g, facteur, gras));
  }
  return spans;
}

List<int> minuteursDe(Json step) => [for (final m in step['minuteurs'] as List) (m as Map)['min'] as int];

// la durée écrite dans le dernier geste (« Enfourner 40 min ») : la cuisson termine l'étape, son minuteur aussi
int? minuteurFinal(Json step) {
  final gestes = gestesDe(step);
  if (gestes.isEmpty) return null;
  final min = gestes.last.where((s) => s['unite'] == 'min').map((s) => (s['valeur'] as num).round()).lastOrNull;
  return min != null && minuteursDe(step).contains(min) ? min : null;
}

// Session pas encore commencée : des étapes existent et personne n'en a encore coché une.
bool derouleParet(Json? week) {
  final steps = List<Json>.from(week?['menu']?['session'] ?? const []);
  return steps.isNotEmpty && steps.every((e) => e['fait'] != true);
}

String mmss(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
