import 'dart:async';

import 'package:flutter/services.dart';
import 'package:ournet_core/ournet_core.dart';

import 'share_inbox.dart';

/// One conversation published to Android's share sheet.
typedef ShareShortcut = ({
  ShareTarget target,
  String label,

  /// The profile picture, and a key that changes with it.
  Uint8List? avatar,
  String? avatarId,
});

/// Android conversation shortcuts (Direct Share): the most recent chats, so
/// they appear at the top of other apps' share sheets and in the launcher's
/// long-press menu. They show names and pictures to the system, so they can
/// be turned off ([setting]); off removes every one.
class ShareShortcuts {
  static const channel = MethodChannel('ournet/shortcuts');
  static const setting = 'shareShortcuts';

  /// How many are published; Android shows about this many in its sheet.
  static const limit = 8;

  final Node node;

  /// The conversations to publish, most recent first.
  final Future<List<ShareShortcut>> Function() load;
  final void Function(Object error) onError;
  Timer? _timer;
  String? _published;
  bool _closed = false;
  ShareShortcuts(this.node, this.load, {required this.onError});

  bool get enabled => node.store.setting(setting) != false;

  /// Publishes after changes settle, so a burst of messages costs one update.
  void schedule([Duration delay = const Duration(seconds: 3)]) {
    if (_closed) return;
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(publish().catchError(onError)));
  }

  Future<void> publish() async {
    if (_closed) return;
    if (!enabled) return clear();
    final chats = (await load()).take(limit).toList();
    final signature = shortcutSignature(chats);
    if (signature == _published || _closed) return;
    await channel.invokeMethod<void>('publish', {
      'chats': [
        for (final chat in chats)
          {
            'id': chat.target.key,
            'label': chat.label,
            'person': !chat.target.group,
            'avatar': chat.avatar,
          },
      ],
    });
    _published = signature;
  }

  /// Removes every published conversation.
  Future<void> clear() async {
    _timer?.cancel();
    _published = null;
    await channel.invokeMethod<void>('clear');
  }

  /// Turns publishing on or off; off removes what was published.
  Future<void> setEnabled(bool on) async {
    node.store.set(setting, on);
    if (on) {
      await publish();
    } else {
      await clear();
    }
  }

  void close() {
    _closed = true;
    _timer?.cancel();
  }
}

/// What decides whether [chats] need publishing again: order, names and
/// pictures.
String shortcutSignature(List<ShareShortcut> chats) => [
  for (final c in chats) '${c.target.key}\u0000${c.label}\u0000${c.avatarId}',
].join('\u0001');
