import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

// à incrémenter à chaque changement de forme d'une réponse mise en cache hors ligne (2 : problèmes du contrôle en objets ; 3 : étapes en gestes et minuteurs)
const versionCache = 3;

Future<void> ecrireCache(SharedPreferences prefs, String cle, Object? donnees) => prefs.setString(cle, jsonEncode({'version': versionCache, 'donnees': donnees}));

// un cache d'une autre version est ignoré, comme s'il n'existait pas
Object? lireCache(SharedPreferences prefs, String cle) {
  final brut = prefs.getString(cle);
  final c = brut == null ? null : jsonDecode(brut);
  return c is Map && c['version'] == versionCache ? c['donnees'] : null;
}
