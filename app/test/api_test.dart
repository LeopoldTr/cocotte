import 'dart:convert';

import 'package:batch_cooking/core/api.dart';
import 'package:batch_cooking/core/home.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('server errors surface as ApiError with the server messages, and the token is sent', () async {
    late http.Request seen;
    final api = Api(
      base: 'https://example.test',
      jeton: 'abc',
      client: MockClient((request) async {
        seen = request;
        return http.Response(
          jsonEncode({
            'erreurs': ['nom : trop court'],
          }),
          400,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await expectLater(api.post('/foyers', {'nom': ''}), throwsA(isA<ApiError>().having((e) => e.erreurs, 'erreurs', ['nom : trop court'])));
    expect(seen.headers['authorization'], 'Bearer abc');
    expect(seen.headers['accept-language'], 'fr');
    expect(seen.headers['x-decalage'], '${DateTime.now().timeZoneOffset.inMinutes}');
    expect(jsonDecode(seen.body), {'nom': ''});
  });

  test('an error that is not the API\'s JSON (proxy page, empty body) is explained in French with its status', () async {
    for (final (status, corps) in [(502, '<html><body>Bad Gateway</body></html>'), (401, '')]) {
      final api = Api(base: 'https://example.test', client: MockClient((_) async => http.Response(corps, status)));
      await expectLater(
        api.get('/moi'),
        throwsA(isA<ApiError>().having((e) => (e.status, e.toString()), 'erreur', (status, 'Le serveur a répondu une erreur ($status), réessaie plus tard.'))),
      );
    }
  });

  test('accented JSON is decoded as UTF-8', () async {
    final api = Api(base: 'https://example.test', client: MockClient((_) async => http.Response.bytes(utf8.encode('{"nom":"Alex"}'), 200)));
    expect((await api.get('/moi'))['nom'], 'Alex');
  });

  test('an update is offered only to CI builds older than the published one', () async {
    Api serving(int? build) => Api(
      base: 'https://example.test',
      client: MockClient(
        (_) async => build == null
            ? http.Response(
                jsonEncode({
                  'erreurs': ['aucune version publiée'],
                }),
                404,
                headers: {'content-type': 'application/json'},
              )
            : http.Response(jsonEncode({'build': build}), 200, headers: {'content-type': 'application/json'}),
      ),
    );
    SharedPreferences.setMockInitialValues({});
    expect(await majAProposer(serving(12), 11), 12);
    expect(await majAProposer(serving(12), 12), isNull);
    expect(await majAProposer(serving(12), 0), isNull);
    expect(await majAProposer(serving(null), 11), isNull);
  });
}
