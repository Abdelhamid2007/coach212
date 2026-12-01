import 'dart:convert';

import 'package:coach212/services/api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final mock = MockClient((req) async => http.Response(
      jsonEncode({'token': 'jwt', 'user': {'id': 'u1', 'email': 'a@t.ma', 'name': 'Amine', 'role': 'client'}}), 200,
      headers: {'content-type': 'application/json'}));

  for (final remember in [true, false]) {
    test('se souvenir de moi : ${remember ? 'session gardée' : 'session oubliée à la fermeture'}', () async {
      SharedPreferences.setMockInitialValues({});
      final api = Api(client: mock, baseUrl: 'http://api')..staySignedIn = remember;
      await api.login('a@t.ma', 'motdepasse1');
      expect(api.token, 'jwt');
      final next = Api(client: mock, baseUrl: 'http://api');
      await next.loadToken();
      expect(next.token, remember ? 'jwt' : null);
    });
  }
}
