import 'dart:convert';

import 'model.dart';
import 'node.dart';

/// A site people have accounts on, and how to tell from that site that an
/// account is theirs.
///
/// Every check is a pure function of what the site returns, so the app
/// fetches and core decides; core never touches the network.
class ExternalPlatform {
  /// Stable ID used on the wire: `github`, `bluesky`, `mastodon`, `reddit`.
  final String id;
  final String label;

  /// Where the person puts their proof, for the link flow.
  final String proofPlace;

  /// A handle in canonical form, or null when it can't be one on this site.
  final String? Function(String handle) normalise;

  /// The account's public page, for people to open.
  final Uri Function(String handle) profile;

  /// What to fetch to check the proof, or null when the app can't check it
  /// (the site has no public API for profiles). Those are shown unchecked.
  final Uri? Function(String handle)? check;

  /// The text the account's owner wrote, from what [check] returned, or null
  /// when the reply isn't a profile. Only fields only the owner can write.
  final String? Function(String body)? ownerText;

  const ExternalPlatform({
    required this.id,
    required this.label,
    required this.proofPlace,
    required this.normalise,
    required this.profile,
    this.check,
    this.ownerText,
  });

  bool get checkable => check != null && ownerText != null;

  static final _github = RegExp(r'^[a-z0-9](?:[a-z0-9]|-(?=[a-z0-9])){0,38}$');
  static final _reddit = RegExp(r'^[a-z0-9_-]{3,20}$');
  static final _domain = RegExp(
    r'^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{0,61}[a-z0-9]$',
  );
  static final _mastodonUser = RegExp(r'^[a-z0-9_]{1,30}$');

  static String _trim(String h) {
    var s = h.trim().toLowerCase();
    if (s.startsWith('@')) s = s.substring(1);
    return s;
  }

  static const github = ExternalPlatform(
    id: 'github',
    label: 'GitHub',
    proofPlace: 'your GitHub profile bio',
    normalise: _githubHandle,
    profile: _githubProfile,
    check: _githubCheck,
    ownerText: _githubText,
  );

  static const bluesky = ExternalPlatform(
    id: 'bluesky',
    label: 'Bluesky',
    proofPlace: 'your Bluesky profile description',
    normalise: _blueskyHandle,
    profile: _blueskyProfile,
    check: _blueskyCheck,
    ownerText: _blueskyText,
  );

  static const mastodon = ExternalPlatform(
    id: 'mastodon',
    label: 'Mastodon',
    proofPlace: 'your Mastodon bio or a profile field',
    normalise: _mastodonHandle,
    profile: _mastodonProfile,
    check: _mastodonCheck,
    ownerText: _mastodonText,
  );

  /// Reddit is closing its public API, so the app can't check proofs.
  /// The browser extension will check them on the page the user is viewing.
  static const reddit = ExternalPlatform(
    id: 'reddit',
    label: 'Reddit',
    proofPlace: 'your Reddit profile "About" description',
    normalise: _redditHandle,
    profile: _redditProfile,
  );

  static const all = [github, bluesky, mastodon, reddit];

  static ExternalPlatform? byId(String id) {
    for (final p in all) {
      if (p.id == id) return p;
    }
    return null;
  }
}

String? _githubHandle(String h) {
  final s = ExternalPlatform._trim(h);
  return ExternalPlatform._github.hasMatch(s) ? s : null;
}

Uri _githubProfile(String h) => Uri.https('github.com', '/$h');
Uri _githubCheck(String h) => Uri.https('api.github.com', '/users/$h');
String? _githubText(String body) => _field(body, ['bio']);

String? _blueskyHandle(String h) {
  final s = ExternalPlatform._trim(h);
  return s.length <= 253 && ExternalPlatform._domain.hasMatch(s) ? s : null;
}

Uri _blueskyProfile(String h) => Uri.https('bsky.app', '/profile/$h');
Uri _blueskyCheck(String h) => Uri.https(
  'public.api.bsky.app',
  '/xrpc/app.bsky.actor.getProfile',
  {'actor': h},
);
String? _blueskyText(String body) => _field(body, ['description']);

/// `user@instance`.
String? _mastodonHandle(String h) {
  final s = ExternalPlatform._trim(h);
  final at = s.indexOf('@');
  if (at < 1 || at != s.lastIndexOf('@')) return null;
  final user = s.substring(0, at), host = s.substring(at + 1);
  return ExternalPlatform._mastodonUser.hasMatch(user) &&
          host.length <= 253 &&
          ExternalPlatform._domain.hasMatch(host)
      ? s
      : null;
}

(String, String) _mastodonParts(String h) {
  final at = h.indexOf('@');
  return (h.substring(0, at), h.substring(at + 1));
}

Uri _mastodonProfile(String h) {
  final (user, host) = _mastodonParts(h);
  return Uri.https(host, '/@$user');
}

Uri _mastodonCheck(String h) {
  final (user, host) = _mastodonParts(h);
  return Uri.https(host, '/api/v1/accounts/lookup', {'acct': user});
}

/// The bio (`note`) and the values of profile fields.
String? _mastodonText(String body) {
  final json = _object(body);
  if (json == null) return null;
  final parts = <String>[
    if (json['note'] case final String note) note,
    if (json['fields'] case final List fields)
      for (final f in fields)
        if (f is Map && f['value'] is String) f['value'] as String,
  ];
  return parts.isEmpty ? null : parts.join('\n');
}

String? _redditHandle(String h) {
  var s = ExternalPlatform._trim(h);
  if (s.startsWith('u/')) s = s.substring(2);
  if (s.startsWith('/u/')) s = s.substring(3);
  return ExternalPlatform._reddit.hasMatch(s) ? s : null;
}

Uri _redditProfile(String h) => Uri.https('www.reddit.com', '/user/$h');

Json? _object(String body) {
  try {
    final v = jsonDecode(body);
    return v is Map<String, dynamic> ? v : null;
  } on FormatException {
    return null;
  }
}

String? _field(String body, List<String> keys) {
  final json = _object(body);
  if (json == null) return null;
  final parts = [
    for (final k in keys)
      if (json[k] case final String v) v,
  ];
  return parts.isEmpty ? null : parts.join('\n');
}

/// An account on another site that a person says is theirs.
class ExternalAccount {
  final String platform;

  /// Canonical: see [ExternalPlatform.normalise].
  final String handle;

  /// The object that made the claim.
  final String id;
  final int created;
  const ExternalAccount(this.platform, this.handle, this.id, this.created);

  ExternalPlatform? get site => ExternalPlatform.byId(platform);
  String get key => '$platform:$handle';

  @override
  String toString() => key;
}

/// Whether an account's proof was found.
enum ProofStatus {
  /// The site shows the owner's proof for this person.
  verified,

  /// The site answered, but the proof isn't there (or names someone else).
  missing,

  /// The app can't check this site; open the profile to see for yourself.
  unchecked,
}

/// Accounts on other sites that people link to their OurNet identity: see
/// notes/trust-graph-web.md.
///
/// A link is two claims that only the owner of each side can make:
///
/// - A public `ext_account {platform, handle}` in `_identity`, signed like
///   any object, says "this account is mine". Newest per account wins; one
///   with `removed: true` unlinks it.
/// - The [proof] text, `ournet:<person>`, put in the account's profile on
///   the other site, says "this person is me".
///
/// Neither alone is enough: anyone can claim an account, and anyone can
/// paste someone else's proof. A link is verified only when both agree, so
/// there is no signature to fit into a 160 character bio.
///
/// Like avatars, claims travel to friends and on to their friends.
class ExternalAccounts {
  static const kind = 'ext_account';
  static const space = '_identity';
  static const proofPrefix = 'ournet:';

  /// Most accounts kept per person; older claims beyond it are ignored.
  static const maxPerPerson = 32;

  final Node node;
  final _cache = <String, List<ExternalAccount>>{};
  ExternalAccounts(this.node);

  /// The text [person] puts in their profiles: `ournet:<person>`.
  static String proof(String person) => '$proofPrefix$person';

  /// The status of [person]'s proof given what the account's owner wrote
  /// on the site ([ExternalPlatform.ownerText]), or null if not a profile.
  ///
  /// Person IDs are base64url, so the proof is matched as a whole token: a
  /// longer ID that starts with this one does not count.
  static ProofStatus status(String person, String? ownerText) {
    if (ownerText == null) return ProofStatus.missing;
    final token = RegExp(
      '(?:^|[^A-Za-z0-9_=-])${RegExp.escape(proof(person))}(?![A-Za-z0-9_=-])',
    );
    return token.hasMatch(ownerText)
        ? ProofStatus.verified
        : ProofStatus.missing;
  }

  /// [person]'s linked accounts, newest claim first. Empty when blocked.
  List<ExternalAccount> of(String person) {
    if (node.blocked.contains(person)) return const [];
    return _cache.putIfAbsent(person, () => _load(person));
  }

  List<ExternalAccount> _load(String person) {
    final seen = <String>{};
    final out = <ExternalAccount>[];
    for (final o in node.store.objects(
      kind: kind,
      space: space,
      author: person,
      limit: maxPerPerson * 4,
    )) {
      if (!o.isPublic || !node.visible(o)) continue;
      final p = o.data['payload'] as Json;
      final site = ExternalPlatform.byId(p['platform'] as String);
      final handle = site?.normalise(p['handle'] as String);
      if (site == null || handle == null) continue;
      if (!seen.add('${site.id}:$handle')) continue;
      if (p['removed'] == true) continue;
      out.add(ExternalAccount(site.id, handle, o.id, o.created));
      if (out.length >= maxPerPerson) break;
    }
    return List.unmodifiable(out);
  }

  /// Called by the node when one of [person]'s claims is stored.
  void changed(String person) => _cache.remove(person);

  /// Claims [handle] on [site] as this person's. Throws [ArgumentError] for
  /// a handle the site can't have.
  Future<SignedObject> link(ExternalPlatform site, String handle) {
    final h = site.normalise(handle);
    if (h == null) {
      throw ArgumentError.value(handle, 'handle', 'Not a ${site.label} handle');
    }
    return node.publish(kind, {'platform': site.id, 'handle': h}, space: space);
  }

  /// Withdraws a claim. Copies already received stay in others' databases
  /// but are no longer shown.
  Future<SignedObject> unlink(ExternalAccount account) => node.publish(kind, {
    'platform': account.platform,
    'handle': account.handle,
    'removed': true,
  }, space: space);
}
