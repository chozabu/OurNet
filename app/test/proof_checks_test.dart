import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ournet/services/proof_checks.dart';
import 'package:ournet_core/ournet_core.dart';

void main() {
  const person = 'AbC-def_123456789012345678901234567890123A=';
  const github = ExternalAccount('github', 'alice', 'x', 0);

  ProofChecks serving(int status, Object body, {List<Uri>? asked}) =>
      ProofChecks(
        client: () => MockClient((request) async {
          asked?.add(request.url);
          return http.Response(jsonEncode(body), status);
        }),
      );

  test('a profile with the proof is verified and remembered', () async {
    final asked = <Uri>[];
    final checks = serving(200, {
      'bio': 'hi ${ExternalAccounts.proof(person)}',
    }, asked: asked);
    expect(checks.last(person, github), isNull);
    expect(await checks.check(person, github), ProofStatus.verified);
    expect(asked.single.toString(), 'https://api.github.com/users/alice');
    expect(checks.last(person, github), ProofStatus.verified);
  });

  test('someone else\'s proof, or no account, is missing', () async {
    expect(
      await serving(200, {
        'bio': ExternalAccounts.proof('someone-else'),
      }).check(person, github),
      ProofStatus.missing,
    );
    expect(await serving(404, {}).check(person, github), ProofStatus.missing);
  });

  test('errors throw, and sites without checks are not fetched', () async {
    final asked = <Uri>[];
    final checks = serving(500, {}, asked: asked);
    await expectLater(checks.check(person, github), throwsA(anything));
    expect(checks.last(person, github), isNull);
    expect(
      await checks.check(
        person,
        const ExternalAccount('reddit', 'foo', 'x', 0),
      ),
      ProofStatus.unchecked,
    );
    expect(asked, hasLength(1));
  });
}
