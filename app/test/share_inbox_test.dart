import 'package:flutter_test/flutter_test.dart';
import 'package:ournet_core/ournet_core.dart';
import 'package:ournet/services/share_inbox.dart';
import 'package:ournet/services/share_shortcuts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'interrupted Android shares retain staged files and do not duplicate text',
    () async {
      final node = Node(await LocalIdentity.create(), Store());
      var acknowledged = false, fail = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ShareInbox.channel, (call) async {
            if (call.method == 'ack') {
              acknowledged = true;
              return null;
            }
            return acknowledged
                ? []
                : [
                    {
                      'id': 'share-1',
                      'text': 'A receipt',
                      'error': '',
                      'files': [
                        {'path': 'staged', 'name': 'receipt.jpg'},
                      ],
                    },
                  ];
          });
      final inbox = ShareInbox(node, (path, name) async {
        if (fail) throw StateError('Storage full');
      }, (_) {});
      await inbox.start();
      expect(acknowledged, false);
      expect(await Everyday(node).items(), hasLength(1));
      fail = false;
      await inbox.drain();
      expect(acknowledged, true);
      expect(await Everyday(node).items(), hasLength(1));
      await inbox.drain();
      expect(await Everyday(node).items(), hasLength(1));
      inbox.close();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ShareInbox.channel, null);
      await node.close();
    },
  );

  group('routing', () {
    const person = ShareTarget.person('alice');
    PendingShare share({
      String text = 'hello',
      String destination = '',
      ShareTarget? shortcut,
      List<({String path, String name})> files = const [],
      String error = '',
    }) => PendingShare(
      id: 'id',
      text: text,
      destination: destination,
      shortcut: shortcut,
      files: files,
      error: error,
    );

    test('the Notes target goes straight to Notes', () {
      expect(routeShare(share(destination: 'notes')), isA<ShareToNotes>());
      expect(
        routeShare(
          share(destination: 'notes', shortcut: person),
          targetAvailable: true,
        ),
        isA<ShareToNotes>(),
      );
    });

    test('a Direct Share conversation opens that chat while it exists', () {
      final route = routeShare(share(shortcut: person), targetAvailable: true);
      expect(route, isA<ShareToChat>());
      expect((route as ShareToChat).target, person);
      // Removed or blocked since: the person chooses instead.
      expect(routeShare(share(shortcut: person)), isA<ShareChoose>());
    });

    test('anything else asks where it goes', () {
      expect(routeShare(share()), isA<ShareChoose>());
      expect(
        routeShare(share(text: '', files: [(path: 'p', name: 'a.jpg')])),
        isA<ShareChoose>(),
      );
    });

    test('a launcher shortcut opens its chat, or is dropped', () {
      final open = share(text: '', destination: 'open', shortcut: person);
      expect(routeShare(open, targetAvailable: true), isA<ShareToChat>());
      expect(routeShare(open), isA<ShareDiscard>());
    });

    test('a share with nothing staged is dropped with its error', () {
      final route = routeShare(share(text: '', error: 'Cannot read'));
      expect(route, isA<ShareDiscard>());
      expect((route as ShareDiscard).message, 'Cannot read');
    });

    test('shortcut IDs round-trip and reject anything else', () {
      for (final t in [
        const ShareTarget.person('abc'),
        const ShareTarget.group('room2:owner:id'),
      ]) {
        expect(ShareTarget.parse(t.key), t);
      }
      for (final bad in [null, '', 'person:', ':x', 'note:x', 'person']) {
        expect(ShareTarget.parse(bad), isNull, reason: '$bad');
      }
    });

    test('candidates are most recent first, then by name', () {
      final ranked = rankShareCandidates([
        (target: const ShareTarget.person('b'), label: 'bob', time: 0),
        (target: const ShareTarget.group('g'), label: 'Group', time: 20),
        (target: const ShareTarget.person('a'), label: 'Alice', time: 0),
        (target: const ShareTarget.person('c'), label: 'Carol', time: 30),
      ]);
      expect([for (final c in ranked) c.target.id], ['c', 'g', 'a', 'b']);
    });

    test('shortcut signatures change with order, names and pictures', () {
      ShareShortcut chat(String id, String label, [String? avatar]) => (
        target: ShareTarget.person(id),
        label: label,
        avatar: null,
        avatarId: avatar,
      );
      final base = shortcutSignature([chat('a', 'A'), chat('b', 'B')]);
      expect(shortcutSignature([chat('a', 'A'), chat('b', 'B')]), base);
      expect(shortcutSignature([chat('b', 'B'), chat('a', 'A')]), isNot(base));
      expect(shortcutSignature([chat('a', 'A2'), chat('b', 'B')]), isNot(base));
      expect(
        shortcutSignature([chat('a', 'A', 'pic'), chat('b', 'B')]),
        isNot(base),
      );
    });
  });

  test('shares wait for a destination and are handed out once', () async {
    final node = Node(await LocalIdentity.create(), Store());
    final queue = <Map<String, Object?>>[
      {
        'id': 'notes',
        'text': 'To notes',
        'error': '',
        'files': <Object>[],
        'destination': 'notes',
        'shortcut': '',
      },
      {
        'id': 'direct',
        'text': 'To Alice',
        'error': '',
        'files': <Object>[],
        'destination': '',
        'shortcut': 'person:alice',
      },
      {
        'id': 'pick',
        'text': '',
        'error': '',
        'files': [
          {'path': 'staged', 'name': 'photo.jpg'},
        ],
        'destination': '',
        'shortcut': 'person:gone',
      },
    ];
    final acked = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ShareInbox.channel, (call) async {
          if (call.method == 'ack') {
            final id = (call.arguments as Map)['id'] as String;
            acked.add(id);
            queue.removeWhere((s) => s['id'] == id);
            return null;
          }
          return [...queue];
        });
    final handed = <String, ShareRoute>{};
    final files = <String>[];
    final inbox = ShareInbox(
      node,
      (path, name) async => files.add(name),
      (_) {},
      onShare: (share, route) => handed[share.id] = route,
      available: (target) async => target.id == 'alice',
    );
    await inbox.start();
    // Notes is written and acknowledged; the rest wait unacknowledged.
    expect(acked, ['notes']);
    expect(await Everyday(node).items(), hasLength(1));
    expect(handed.keys, unorderedEquals(['direct', 'pick']));
    expect((handed['direct'] as ShareToChat).target.id, 'alice');
    expect(handed['pick'], isA<ShareChoose>());
    // Another share arriving does not hand out the waiting ones again.
    handed.clear();
    await inbox.drain();
    expect(handed, isEmpty);
    // Until one could not be shown and is released.
    final pick = PendingShare.from(queue.firstWhere((s) => s['id'] == 'pick'));
    expect(pick.files.single.name, 'photo.jpg');
    inbox.release(pick);
    await inbox.drain();
    expect(handed.keys, ['pick']);
    // Choosing Notes from the sheet writes the files and acknowledges.
    await inbox.saveToNotes(pick);
    expect(files, ['photo.jpg']);
    expect(acked, ['notes', 'pick']);
    inbox.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ShareInbox.channel, null);
    await node.close();
  });
}
