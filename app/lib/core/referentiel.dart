import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';
import 'api.dart';
import 'cache.dart';

// Les vocabulaires servis par GET /reference (bc/referentiel.ts) : équipements, régimes, allergènes, pays, lieux de courses, rayons
class Referentiel {
  Referentiel(this.json)
    : equipements = {for (final e in _liste(json, 'equipements')) e['cle'] as String: (libelle: e['libelle'] as String, exemples: e['exemples'] as String?)},
      regimes = {for (final r in _liste(json, 'regimes')) r['cle'] as String: (court: r['court'] as String, resume: r['resume'] as String, aide: r['aide'] as String)},
      allergenes = {for (final a in _liste(json, 'allergenes')) a['cle'] as String: a['libelle'] as String},
      pays = {for (final p in _liste(json, 'pays')) p['cle'] as String: p['nom'] as String},
      lieuxCourses = {for (final l in _liste(json, 'lieux_courses')) l['cle'] as String: (libelle: l['libelle'] as String, resume: l['resume'] as String)},
      rayons = List<String>.from(json['rayons'] ?? const []),
      _nomsRayons = {for (final r in _liste(json, 'rayons_noms')) r['cle'] as String: r['libelle'] as String};

  // pas encore chargé ni en cache : les codes s'affichent tels quels
  static final vide = Referentiel(const {});

  final Json json;
  final Map<String, ({String libelle, String? exemples})> equipements;
  final Map<String, ({String court, String resume, String aide})> regimes;
  // en minuscules, comme dans une phrase
  final Map<String, String> allergenes;
  final Map<String, String> pays;
  final Map<String, ({String libelle, String resume})> lieuxCourses;
  // dans l'ordre d'un parcours de magasin
  final List<String> rayons;

  final Map<String, String> _nomsRayons;

  // un titre qui n'est pas un rayon (« Perso ») reste tel quel
  String rayon(String cle) => _nomsRayons[cle] ?? cle;

  String allergene(String code) => allergenes[code] ?? code;

  static List<Json> _liste(Json json, String cle) => List<Json>.from(json[cle] ?? const []);
}

// Lu une fois par lancement et par langue, gardé pour le hors-ligne ; sans réseau (frais : false), le dernier reçu dans cette langue, à défaut dans l'autre
Future<(Referentiel, bool)> chargerReferentiel(Api api) async {
  final prefs = await SharedPreferences.getInstance();
  final cle = 'cache-reference-$langue';
  try {
    final json = await api.get('/reference') as Json;
    await ecrireCache(prefs, 'cache-reference', json);
    await ecrireCache(prefs, cle, json);
    return (Referentiel(json), true);
  } on Exception {
    final cache = (lireCache(prefs, cle) ?? lireCache(prefs, 'cache-reference')) as Json?;
    return (cache == null ? Referentiel.vide : Referentiel(cache), false);
  }
}
