import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../l10n/l10n.dart';

typedef Json = Map<String, dynamic>;

const defaultBase = String.fromEnvironment('API', defaultValue: 'https://batch.tripot.dev');

// build publié sur le Play Store (--dart-define=PLAY=true) : le Play Store interdit à une app de se mettre à jour elle-même
const surPlay = bool.fromEnvironment('PLAY');

class ApiError implements Exception {
  ApiError(this.status, this.erreurs);
  final int status;
  final List<String> erreurs;

  @override
  String toString() => erreurs.join('\n');
}

class Api {
  Api({http.Client? client, this.base = defaultBase, this.jeton}) : _client = client ?? http.Client();

  final http.Client _client;
  final String base;
  String? jeton;

  // une lecture qui traîne (réseau faible au magasin) bascule sur les données enregistrées
  Future<dynamic> send(String method, String path, [Object? body]) async {
    final request = http.Request(method, Uri.parse('$base$path'))..headers['content-type'] = 'application/json'
      ..headers['accept-language'] = langue;
    if (jeton != null) request.headers['authorization'] = 'Bearer $jeton';
    if (body != null) request.body = jsonEncode(body);
    final envoi = _client.send(request);
    final response = await http.Response.fromStream(await (method == 'GET' ? envoi.timeout(const Duration(seconds: 10)) : envoi));
    if (response.statusCode >= 400) {
      final data = _json(response.bodyBytes);
      final erreurs = data is Map && data['erreurs'] is List
          ? List<String>.from(data['erreurs'])
          : [traduction.erreurServeur(response.statusCode)];
      throw ApiError(response.statusCode, erreurs);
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
