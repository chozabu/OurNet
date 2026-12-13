import 'package:flutter/material.dart';

import '../services/share_inbox.dart';

/// Where the person chose to put a share.
sealed class ShareChoice {
  const ShareChoice();
}

class ShareChoiceNotes extends ShareChoice {
  const ShareChoiceNotes();
}

class ShareChoiceWall extends ShareChoice {
  const ShareChoiceWall();
}

class ShareChoiceChat extends ShareChoice {
  final ShareTarget target;
  const ShareChoiceChat(this.target);
}

/// A short description of [share] for the sheet's heading.
String shareSummary(PendingShare share) {
  final files = share.files.length;
  final text = share.text.trim().replaceAll(RegExp(r'\s+'), ' ');
  final parts = [
    if (files == 1) share.files.first.name,
    if (files > 1) '$files files',
    if (text.isNotEmpty)
      '“${text.length > 80 ? '${text.substring(0, 80)}…' : text}”',
  ];
  return parts.join(' · ');
}

/// The "Share to…" sheet: Notes, a wall post for text, and every chat, most
/// recent first, with a search. Pops with a [ShareChoice], or null when
/// dismissed.
class ShareSheet extends StatefulWidget {
  final PendingShare share;
  final List<ShareCandidate> chats;
  final Widget Function(ShareTarget target) avatar;
  final bool wall;
  const ShareSheet({
    super.key,
    required this.share,
    required this.chats,
    required this.avatar,
    this.wall = false,
  });

  @override
  State<ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<ShareSheet> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _query.trim().toLowerCase();
    final chats = query.isEmpty
        ? widget.chats
        : [
            for (final c in widget.chats)
              if (c.label.toLowerCase().contains(query)) c,
          ];
    final summary = shareSummary(widget.share);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Text('Share to…', style: theme.textTheme.titleLarge),
          ),
          if (summary.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                summary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (widget.share.error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                widget.share.error,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          ListTile(
            leading: const CircleAvatar(child: Icon(Icons.sticky_note_2)),
            title: const Text('Notes'),
            subtitle: const Text('Save it to your own notes'),
            onTap: () => Navigator.pop(context, const ShareChoiceNotes()),
          ),
          if (widget.wall)
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.dashboard)),
              title: const Text('Wall post'),
              subtitle: const Text('Post it on your wall'),
              onTap: () => Navigator.pop(context, const ShareChoiceWall()),
            ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search chats',
                isDense: true,
              ),
            ),
          ),
          if (chats.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                widget.chats.isEmpty ? 'No chats yet' : 'No chats match',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          for (final chat in chats)
            ListTile(
              leading: widget.avatar(chat.target),
              title: Text(
                chat.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: chat.target.group ? const Text('Group chat') : null,
              onTap: () => Navigator.pop(context, ShareChoiceChat(chat.target)),
            ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
