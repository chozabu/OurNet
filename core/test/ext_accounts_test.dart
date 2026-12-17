import 'dart:convert';

import 'package:ournet_core/ournet_core.dart';
import 'package:test/test.dart';
import 'enrolment_test.dart' show befriend;

/// Linked accounts travel like avatars, newest claim per account wins, and
/// a link is verified only when the site shows the owner's proof.
void main() {
  group('claims', () {
    late Node alice, bob, carol;

    setUp(() async {
      alice = Node(await LocalIdentity.create(), Store());
      bob = Node(await LocalIdentity.create(), Store());
      carol = Node(await LocalIdentity.create(), Store());
      await befriend(alice, bob);
      await befriend(bob, carol);
    });

    tearDown(() async {
      for (final n in [alice, bob, carol]) {
        await n.close();
      }
    });

    test('reach friends and their friends', () async {
      await alice.externalAccounts.link(ExternalPlatform.github, '@Alice-X');
      expect(alice.externalAccounts.of(alice.person).map((a) => a.key), [
        'github:alice-x',
      ]);
      await syncPair(alice, bob);
      await syncPair(bob, carol);
      expect(carol.externalAccounts.of(alice.person).map((a) => a.key), [
        'github:alice-x',
      ]);
    });

    test('newest claim per account wins, and removal unlinks', () async {
      final a = alice.externalAccounts;
      await a.link(ExternalPlatform.reddit, 'u/Foo_Bar');
      await a.link(ExternalPlatform.bluesky, 'alice.example.com');
      expect(a.of(alice.person).map((x) => x.key), [
        'bluesky:alice.example.com',
        'reddit:foo_bar',
      ]);
      await a.unlink(a.of(alice.person).last);
      await syncPair(alice, bob);
      expect(bob.externalAccounts.of(alice.person).map((x) => x.key), [
        'bluesky:alice.example.com',
      ]);
      // Linking again after a removal brings it back.
      await a.link(ExternalPlatform.reddit, 'foo_bar');
      await syncPair(alice, bob);
      expect(bob.externalAccounts.of(alice.person), hasLength(2));
    });

    test('blocked people show no accounts', () async {
      await alice.externalAccounts.link(ExternalPlatform.github, 'alice');
      await syncPair(alice, bob);
      expect(bob.externalAccounts.of(alice.person), hasLength(1));
      await bob.setContactState(alice.person, ContactState.blocked);
      expect(bob.externalAccounts.of(alice.person), isEmpty);
    });

    test('handles a site cannot have are refused', () {
      expect(
        () => alice.externalAccounts.link(ExternalPlatform.github, 'a b'),
        throwsArgumentError,
      );
      expect(
        () => alice.externalAccounts.link(ExternalPlatform.mastodon, 'alice'),
        throwsArgumentError,
      );
    });
  });

  test('content checks', () {
    expect(
      validContent('ext_account', {'platform': 'github', 'handle': 'a'}),
      isTrue,
    );
    expect(
      validContent('ext_account', {
        'platform': 'future_site',
        'handle': 'x',
        'removed': true,
      }),
      isTrue,
    );
    expect(
      validContent('ext_account', {'platform': 'Git Hub', 'handle': 'a'}),
      isFalse,
    );
    expect(
      validContent('ext_account', {'platform': 'github', 'handle': ' '}),
      isFalse,
    );
    expect(validContent('ext_account', {'platform': 'github'}), isFalse);
  });

  group('handles', () {
    test('normalise per site', () {
      expect(ExternalPlatform.github.normalise(' @Chozabu '), 'chozabu');
      expect(ExternalPlatform.github.normalise('-bad'), isNull);
      expect(ExternalPlatform.github.normalise('a--b'), isNull);
      expect(ExternalPlatform.reddit.normalise('/u/Some_One'), 'some_one');
      expect(ExternalPlatform.reddit.normalise('ab'), isNull);
      expect(
        ExternalPlatform.bluesky.normalise('@Alice.bsky.social'),
        'alice.bsky.social',
      );
      expect(ExternalPlatform.bluesky.normalise('alice'), isNull);
      expect(
        ExternalPlatform.mastodon.normalise('@Alice@Mastodon.Social'),
        'alice@mastodon.social',
      );
      expect(ExternalPlatform.mastodon.normalise('a@b@c.d'), isNull);
    });

    test('profile and check URLs', () {
      expect(
        ExternalPlatform.mastodon.check!('alice@example.social').toString(),
        'https://example.social/api/v1/accounts/lookup?acct=alice',
      );
      expect(
        ExternalPlatform.mastodon.profile('alice@example.social').toString(),
        'https://example.social/@alice',
      );
      expect(ExternalPlatform.reddit.checkable, isFalse);
      expect(ExternalPlatform.github.checkable, isTrue);
    });
  });

  group('proofs', () {
    const person = 'AbC-def_123456789012345678901234567890123A=';
    final proof = ExternalAccounts.proof(person);

    test('found as a whole token in owner text only', () {
      expect(
        ExternalAccounts.status(person, 'hi\n$proof\nbye'),
        ProofStatus.verified,
      );
      expect(
        ExternalAccounts.status(person, '<p>Me: $proof</p>'),
        ProofStatus.verified,
      );
      // A longer ID that starts with this one doesn't count.
      expect(ExternalAccounts.status(person, '${proof}X'), ProofStatus.missing);
      expect(ExternalAccounts.status(person, 'x$proof'), ProofStatus.missing);
      expect(ExternalAccounts.status(person, null), ProofStatus.missing);
    });

    test('read from each site\'s reply', () {
      expect(
        ExternalPlatform.github.ownerText!(
          jsonEncode({'login': 'a', 'bio': 'dev. $proof'}),
        ),
        'dev. $proof',
      );
      expect(
        ExternalPlatform.bluesky.ownerText!(jsonEncode({'description': proof})),
        proof,
      );
      final masto = ExternalPlatform.mastodon.ownerText!(
        jsonEncode({
          'note': '<p>hello</p>',
          'fields': [
            {'name': 'OurNet', 'value': proof},
          ],
        }),
      );
      expect(ExternalAccounts.status(person, masto), ProofStatus.verified);
      expect(ExternalPlatform.github.ownerText!('<html>'), isNull);
      expect(ExternalPlatform.github.ownerText!('[]'), isNull);
    });
  });
}
