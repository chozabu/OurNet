import 'package:flutter/services.dart';
import 'package:ournet_core/ournet_core.dart';

/// A conversation something can be shared to: a direct chat with a person,
/// or a group's chat. [key] is also the Android conversation shortcut's ID.
class ShareTarget {
  final bool group;

  /// The person, or the group's space.
  final String id;
  const ShareTarget.person(this.id) : group = false;
  const ShareTarget.group(this.id) : group = true;

  String get key => group ? 'group:$id' : 'person:$id';

  /// The target a [key] names, or null for anything else.
  static ShareTarget? parse(String? key) {
    if (key == null) return null;
    final split = key.indexOf(':');
    if (split <= 0 || split == key.length - 1) return null;
    final id = key.substring(split + 1);
    return switch (key.substring(0, split)) {
      'person' => ShareTarget.person(id),
      'group' => ShareTarget.group(id),
      _ => null,
    };
  }

  @override
  bool operator ==(Object other) =>
      other is ShareTarget && other.group == group && other.id == id;

  @override
  int get hashCode => Object.hash(group, id);

  @override
  String toString() => key;
}

/// What another app shared, staged by Android (MainActivity) until a
/// destination has it.
class PendingShare {
  final String id;
  final String text;
  final List<({String path, String name})> files;

  /// Why some of it could not be staged, or empty.
  final String error;

  /// `notes` from the "OurNet → Notes" share target, `open` from a
  /// conversation shortcut tapped in the launcher, empty otherwise.
  final String destination;

  /// The conversation picked in Android's share sheet (Direct Share), or the
  /// one whose launcher shortcut was tapped.
  final ShareTarget? shortcut;
  const PendingShare({
    required this.id,
    this.text = '',
    this.files = const [],
    this.error = '',
    this.destination = '',
    this.shortcut,
  });

  factory PendingShare.from(Map<dynamic, dynamic> raw) => PendingShare(
    id: raw['id'] as String,
    text: raw['text'] as String? ?? '',
    files: [
      for (final f in (raw['files'] as List? ?? const []).cast<Map>())
        (path: f['path'] as String, name: f['name'] as String),
    ],
    error: raw['error'] as String? ?? '',
    destination: raw['destination'] as String? ?? '',
    shortcut: ShareTarget.parse(raw['shortcut'] as String?),
  );

  /// Nothing to put anywhere: a launcher shortcut, or a share that failed.
  bool get isEmpty => text.isEmpty && files.isEmpty;
}

/// Where a pending share goes without asking.
sealed class ShareRoute {
  const ShareRoute();
}

/// Straight into the person's notes: the "OurNet → Notes" target.
class ShareToNotes extends ShareRoute {
  const ShareToNotes();
}

/// Into the composer of [target]'s conversation, to be sent from there.
class ShareToChat extends ShareRoute {
  final ShareTarget target;
  const ShareToChat(this.target);
}

/// Nothing to place: dropped, with [message] shown if there is one.
class ShareDiscard extends ShareRoute {
  final String? message;
  const ShareDiscard([this.message]);
}

/// The person picks where it goes.
class ShareChoose extends ShareRoute {
  const ShareChoose();
}

/// Where [share] goes: [targetAvailable] says whether its shortcut's
/// conversation can still be written to (not removed, left or blocked).
ShareRoute routeShare(PendingShare share, {bool targetAvailable = false}) {
  final target = share.shortcut;
  if (share.destination == 'open') {
    return target != null && targetAvailable
        ? ShareToChat(target)
        : const ShareDiscard('That conversation is no longer available');
  }
  if (share.isEmpty) {
    return ShareDiscard(share.error.isEmpty ? null : share.error);
  }
  if (share.destination == 'notes') return const ShareToNotes();
  if (target != null && targetAvailable) return ShareToChat(target);
  return const ShareChoose();
}

/// A conversation offered as a share destination, with when it was last
/// written in.
typedef ShareCandidate = ({ShareTarget target, String label, int time});

/// [candidates] most recent first, then by name: the order of the share
/// picker and of Android's conversation shortcuts.
List<ShareCandidate> rankShareCandidates(Iterable<ShareCandidate> candidates) {
  final sorted = candidates.toList();
  sorted.sort((a, b) {
    final time = b.time.compareTo(a.time);
    if (time != 0) return time;
    final label = a.label.toLowerCase().compareTo(b.label.toLowerCase());
    return label != 0 ? label : a.target.key.compareTo(b.target.key);
  });
  return sorted;
}

/// Shares from other apps (Android). Native files remain staged until a
/// destination has committed them, and the share is acknowledged only then.
/// Per-part checkpoints make repeated intents and interrupted imports safe
/// to retry.
class ShareInbox {
  static const channel = MethodChannel('ournet/share');
  final Node node;

  /// Adds a staged file to the person's notes.
  final Future<void> Function(String path, String name) file;
  final void Function(String?) onResult;

  /// Shares that do not go straight to Notes: the app opens the chat or asks
  /// where to put them, and calls [ack] once they are placed. Without it,
  /// everything goes to Notes.
  final void Function(PendingShare share, ShareRoute route)? onShare;

  /// Whether a shortcut's conversation can still be written to.
  final Future<bool> Function(ShareTarget target)? available;

  /// Handed to [onShare] and not yet acknowledged: not handed again.
  final _presented = <String>{};
  bool busy = false;
  bool _again = false;
  ShareInbox(
    this.node,
    this.file,
    this.onResult, {
    this.onShare,
    this.available,
  });

  Future<void> start() async {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') await drain();
    });
    await drain();
  }

  Future<void> drain() async {
    if (busy) {
      _again = true;
      return;
    }
    busy = true;
    try {
      do {
        _again = false;
        final shares = await channel.invokeListMethod<dynamic>('pending') ?? [];
        for (final raw in shares) {
          final share = PendingShare.from(raw as Map);
          if (_presented.contains(share.id)) continue;
          final target = share.shortcut;
          final route = routeShare(
            share,
            targetAvailable:
                target != null && await (available?.call(target) ?? false),
          );
          switch (route) {
            case ShareToNotes():
              await saveToNotes(share);
            case ShareDiscard(:final message):
              await ack(share);
              if (message != null) onResult(message);
            case ShareToChat() || ShareChoose():
              final handler = onShare;
              if (handler == null) {
                await saveToNotes(share);
              } else {
                _presented.add(share.id);
                handler(share, route);
              }
          }
        }
      } while (_again);
    } on MissingPluginException {
      // Started by the connection service before an activity existed; the
      // app drains again when it comes to the front.
    } catch (e) {
      onResult('Share is waiting to import: $e');
    } finally {
      busy = false;
    }
  }

  /// Whether [part] of [share] ('text', or a file's index) is already placed.
  bool done(PendingShare share, String part) =>
      node.store.setting('share/${share.id}/$part') == true;

  void mark(PendingShare share, String part) =>
      node.store.set('share/${share.id}/$part', true);

  /// Writes [share] into the person's notes (the text as an Everyday note,
  /// each file as an attachment), then acknowledges it.
  Future<void> saveToNotes(PendingShare share) async {
    if (share.text.isNotEmpty && !done(share, 'text')) {
      await Everyday(node).write({
        'type': 'note',
        'text': share.text,
        'entry': 'share/${share.id}/text',
      });
      mark(share, 'text');
    }
    for (final (index, f) in share.files.indexed) {
      if (done(share, '$index')) continue;
      await file(f.path, f.name);
      mark(share, '$index');
    }
    await ack(share);
    onResult(share.error.isEmpty ? null : share.error);
  }

  /// Removes [share] and its staged files: it has a destination, or was
  /// discarded.
  Future<void> ack(PendingShare share) async {
    await channel.invokeMethod<void>('ack', {'id': share.id});
    _presented.remove(share.id);
  }

  /// Lets [share] be handed out again by the next [drain], for one that
  /// could not be shown.
  void release(PendingShare share) => _presented.remove(share.id);

  void close() {
    channel.setMethodCallHandler(null);
  }
}
