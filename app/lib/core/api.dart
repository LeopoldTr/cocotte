import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../l10n/l10n.dart';
import 'state.dart';

typedef Json = Map<String, dynamic>;

const defaultBase = String.fromEnvironment('API', defaultValue: 'https://batch.tripot.dev');

// dans le navigateur, l'app est servie par l'API elle-même (/web/) : elle lui parle sur la même origine
final baseParDefaut = kIsWeb && !const bool.hasEnvironment('API') ? Uri.base.origin : defaultBase;

// build publié sur le Play Store (--dart-define=PLAY=true) : le Play Store interdit à une app de se mettre à jour elle-même
const surPlay = bool.fromEnvironment('PLAY');

class ApiError implements Exception {
  ApiError(this.status, this.erreurs, {this.raison, this.parApi = true});
  final int status;
  final List<String> erreurs;
  // pourquoi, sans phrase autour, quand l'écran écrit la sienne (aucune semaine ne tient : « le budget… »)
  final String? raison;
  // false : la page d'erreur d'un intermédiaire (Traefik répond 404 quand le conteneur est arrêté), l'API n'a rien refusé
  final bool parApi;

  @override
  String toString() => erreurs.join('\n');
}

class Api {
  Api({http.Client? client, String? base, this.jeton}) : _client = client ?? http.Client(), base = base ?? baseParDefaut;

  final http.Client _client;
  final String base;
  String? jeton;

  // une lecture qui traîne (réseau faible au magasin) bascule sur les données enregistrées
  Future<dynamic> send(String method, String path, [Object? body]) async {
    final request = http.Request(method, Uri.parse('$base$path'))..headers['content-type'] = 'application/json'
      ..headers['accept-language'] = langue
      // un séjour se compte à l'heure de l'endroit où l'on est
      ..headers['x-decalage'] = '${AppState.decalage}';
    if (jeton != null) request.headers['authorization'] = 'Bearer $jeton';
    if (body != null) request.body = jsonEncode(body);
    final envoi = _client.send(request);
    final response = await http.Response.fromStream(await (method == 'GET' ? envoi.timeout(const Duration(seconds: 10)) : envoi));
    if (response.statusCode >= 400) {
      final data = _json(response.bodyBytes);
      final parApi = data is Map && data['erreurs'] is List;
      final erreurs = parApi ? List<String>.from(data['erreurs']) : [traduction.erreurServeur(response.statusCode)];
      throw ApiError(response.statusCode, erreurs, raison: data is Map ? data['raison'] as String? : null, parApi: parApi);
    }
    return response.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes));
  }

  // la page d'erreur d'un intermédiaire (proxy, passerelle) ou un corps vide ne sont pas le JSON de l'API
  static Object? _json(List<int> octets) {
    try {
      return jsonDecode(utf8.decode(octets));
    } on FormatException {
      return null;
    }
  }

  Future<dynamic> get(String path) => send('GET', path);
  Future<dynamic> post(String path, [Object? body]) => send('POST', path, body ?? const {});
  Future<dynamic> put(String path, Object body) => send('PUT', path, body);
  Future<dynamic> patch(String path, Object body) => send('PATCH', path, body);
  Future<dynamic> delete(String path, [Object? body]) => send('DELETE', path, body);
}
