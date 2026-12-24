import '../core/api.dart';
import '../core/doses.dart';
import '../recettes/doses.dart';
import 'gestes.dart';

final _liaison = RegExp(r"^\s*(?:de |du |des |d['’])\s*$");
final _pieces = RegExp(r'(?:^|\s)(\d+|[¼½¾])\s+$');

// Ce qu'on verse à une étape, lu dans ses gestes : « 450 g » suivi de « de lentilles corail ». Au moindre doute, rien :
// une dose sans nom ferait croire que la liste est complète. Le texte de l'étape, lui, est toujours écrit en entier.
List<Dose> dosesDe(Json step, num facteur, Map<String, String> icones) {
  final doses = <Dose>[];
  var chiffrees = false;
  for (final g in gestesDe(step)) {
    for (final (i, s) in g.indexed) {
      if (s.containsKey('qte') && !_suivieDeSonNom(g, i)) return const [];
      if (s['ingredient'] case final String cle) {
        final quantite = _quantiteDe(g, i, facteur);
        chiffrees = chiffrees || quantite.isNotEmpty;
        doses.add((quantite: quantite, nom: s['texte'] as String, icone: icones[cle]));
      }
    }
  }
  return chiffrees ? doses : const [];
}

bool _suivieDeSonNom(List<Json> g, int i) => i + 2 < g.length && _liaison.hasMatch(g[i + 1]['texte'] as String? ?? '') && g[i + 2].containsKey('ingredient');

String _quantiteDe(List<Json> g, int i, num facteur) {
  if (i >= 2 && g[i - 2].containsKey('qte') && _suivieDeSonNom(g, i - 2)) return segmentTexte(g[i - 2], facteur);
  // « 2 oignons » : écrit dans la phrase, le nombre ne suit pas les portions ; il n'est vrai qu'à l'échelle 1
  if (i >= 1 && facteur == 1) return _pieces.firstMatch(g[i - 1]['texte'] as String? ?? '')?[1] ?? '';
  return '';
}

// les ingrédients que l'étape nomme et qui ont un dessin
List<String> dessinsDe(Json step, Map<String, String> icones) => [
  for (final g in gestesDe(step))
    for (final s in g) ?icones[s['ingredient']],
];
