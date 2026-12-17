import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:ournet_core/ournet_core.dart';

/// Checks linked accounts' proofs against the sites' public profile APIs
/// (see [ExternalAccounts]). Core decides what counts; this only fetches.
///
/// Fetching tells the site this device's address and which account is being
/// looked at, so checks run only when someone asks: when linking, or on
/// "Check" in a person's details. Never in the background.
class ProofChecks {
  static const _maxBytes = 256 * 1024;
  static const _timeout = Duration(seconds: 8);
  static const _fresh = Duration(minutes: 10);
  static const _userAgent = 'OurNet account link check';

  ProofChecks({http.Client Function()? client})
    : _client = client ?? http.Client.new;
  final http.Client Function() _client;

  final _results = <String, ({ProofStatus status, DateTime at})>{};

  /// The last result for [person]'s [account], if still fresh.
  ProofStatus? last(String person, ExternalAccount account) {
    final r = _results['$person/${account.key}'];
    if (r == null || DateTime.now().difference(r.at) > _fresh) return null;
    return r.status;
  }

  /// Whether the site shows [person]'s proof on [account]. Throws when the
  /// site can't be reached or answers with an error.
  Future<ProofStatus> check(String person, ExternalAccount account) async {
    final site = account.site;
    if (site == null || !site.checkable) return ProofStatus.unchecked;
    final client = _client();
    try {
      final request = http.Request('GET', site.check!(account.handle)!)
        ..followRedirects = true
        ..maxRedirects = 3
        ..headers['user-agent'] = _userAgent
        ..headers['accept'] = 'application/json';
      final response = await client.send(request).timeout(_timeout);
      if (response.statusCode == 404) {
        return _keep(person, account, ProofStatus.missing);
      }
      if (response.statusCode != 200) {
        throw http.ClientException(
          '${site.label} answered ${response.statusCode}',
        );
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(_timeout)) {
        bytes.add(chunk);
        if (bytes.length > _maxBytes) {
          throw http.ClientException('${site.label} profile too large');
        }
      }
      final body = utf8.decode(bytes.takeBytes(), allowMalformed: true);
      final status = ExternalAccounts.status(person, site.ownerText!(body));
      return _keep(person, account, status);
    } finally {
      client.close();
    }
  }

  ProofStatus _keep(
    String person,
    ExternalAccount account,
    ProofStatus status,
  ) {
    _results['$person/${account.key}'] = (status: status, at: DateTime.now());
    return status;
  }
}
