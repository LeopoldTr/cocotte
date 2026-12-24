

import '../core/api.dart';
import '../core/weeks.dart';
import '../l10n/l10n.dart';

const unites = ['g', 'ml', 'piece', 'cs', 'cc'];

String fold(String s) {
  const from = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæ';
  const to = 'aaaaaaceeeeiiiinooooouuuuyyoa';
  final buffer = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = from.indexOf(c);
    buffer.write(i < 0 ? c : to[i]);
  }
  return buffer.toString();
}

String nombreCourt(num v) => v >= 10 || (v * 10).round() % 10 == 0 ? '${v.round()}' : decimal(v, 1);

// Un ingrédient appris sans allergènes connus interdit de promettre « aucun allergène ».
String phraseAllergenes(List<String> presents, List<String> inconnus, {required int reglementaires}) => '${_constatAllergenes(presents, inconnus, reglementaires)}. ${traduction.recRappelAllergenes}';

String _constatAllergenes(List<String> presents, List<String> inconnus, int reglementaires) {
  final t = traduction;
  final aucun = reglementaires > 0 ? t.recAucunAllergeneN(reglementaires) : t.recAucunAllergene;
  if (inconnus.isEmpty) return presents.isEmpty ? aucun : presents.join(', ');
  final aVerifier = t.recAVerifier(inconnus.join(', '));
  return presents.isEmpty ? t.recInconnusPour(aVerifier) : t.recPresentsInconnusPour(presents.join(', '), aVerifier);
}

// Pièces et cuillères se comptent au quart près : « ¼ citron », « ¾ cc » plutôt que « 0,4 pièce » ou « 0,8 cc ».
String _quarts(num q) {
  final quarts = (q * 4).round().clamp(1, 1 << 30);
  final entier = quarts ~/ 4;
  final reste = ['', '¼', '½', '¾'][quarts % 4];
  return entier == 0 ? reste : '$entier$reste';
}

Map<String, String> get _cuilleres => {'cs': traduction.recCuillereSoupe, 'cc': traduction.recCuillereCafe};

// Les petites doses se mesurent à la cuillère (cs = 15 ml, cc = 5 ml) à la demi près : 45 ml → 3 c. à soupe, 150 ml reste 150 ml ; une poudre en g seulement si son g_par_cs est connu.
(num, String)? _enCuilleres(num q, String unite, num? gParCs) {
  final cs = switch (unite) {
    'ml' => q / 15,
    'g' when gParCs != null && gParCs > 0 => q / gParCs,
    _ => null,
  };
  if (cs == null || cs > 4) return null;
  num demi(num x) => (x * 2).round().clamp(1, 1 << 30) / 2;
  return cs >= 1 ? (demi(cs), 'cs') : (demi(cs * 3), 'cc');
}

String _dose(num q, String unite, {num? gParCs}) {
  if (_enCuilleres(q, unite, gParCs) case (final n, final u)) return _dose(n, u);
  return switch (unite) {
    'piece' => _quarts(q),
    'cs' || 'cc' => '${_quarts(q)} ${_cuilleres[unite]}',
    _ => '${nombreCourt(q)} $unite',
  };
}

String quantite(Json l, {num facteur = 1, num? gParCs}) => _dose((l['qte'] as num) * facteur, l['unite'] as String, gParCs: gParCs);

String _exact(num v) => v == v.roundToDouble() ? '${v.round()}' : (langue == 'fr' ? '$v'.replaceAll('.', ',') : '$v');

// Un jeton de quantité d'une étape : une dose suit les portions (à l'échelle 1, seules les cuillères sont réécrites), une mesure (°C, %, min, L) reste telle qu'écrite.
String segmentTexte(Json s, num facteur) => switch (s) {
  {'qte': final num q, 'unite': final String u} => switch (_dose(q * facteur, u)) {
    final dose when facteur == 1 && !_cuilleres.values.any(dose.endsWith) => '${_exact(q)} $u',
    final dose => dose,
  },
  {'valeur': final num v, 'unite': final String u} => '${_exact(v)} $u',
  _ => s['texte'] as String,
};
