part of 'app.dart';

/// Shares from other apps (Android): the "Share to…" sheet, a chat's
/// composer prefilled with what was shared, and the recent chats published
/// as Android conversation shortcuts. Nothing is ever sent without the
/// person pressing send; the native share is acknowledged only once its
/// destination has it (see [ShareInbox]).
extension _ShareTargets on _OurNetAppState {
  /// A share [ShareInbox] did not put in Notes itself.
  void receiveShare(PendingShare share, ShareRoute route) {
    if (route case ShareToChat(:final target)) {
      unawaited(
        stageShare(share, target).catchError((Object e) {
          shareInbox?.release(share);
          notice('Could not open the chat: $e');
        }),
      );
      return;
    }
    shareQueue.add(share);
    unawaited(presentShares());
  }

  /// Asks where each queued share goes, one at a time.
  Future<void> presentShares() async {
    if (sharePickerOpen) return;
    sharePickerOpen = true;
    try {
      while (shareQueue.isNotEmpty && mounted) {
        final share = shareQueue.removeAt(0);
        try {
          await chooseShareDestination(share);
        } catch (e) {
          shareInbox?.release(share);
          notice('Share is waiting: $e');
        }
      }
    } finally {
      sharePickerOpen = false;
    }
  }

  /// A context under the app's navigator, once there is one.
  Future<BuildContext?> shareContext() async {
    for (var i = 0; i < 100 && mounted; i++) {
      final context = noteNavigator.currentContext;
      if (context != null && context.mounted) return context;
      await WidgetsBinding.instance.endOfFrame;
    }
    return null;
  }

  /// Every chat that can be shared to, most recent first: friends and
  /// accepted conversations (not blocked people), and groups.
  Future<List<ShareCandidate>> shareCandidates() async {
    final recent = {
      for (final r in node.store.recentConversations(node.person))
        r.peer: r.created,
    };
    final persons = {
      ...people,
      for (final d in node.distant.conversations())
        if (d.accepted) d.person,
    }.where((p) => !node.blocked.contains(p) && p != node.person);
    final rooms = (await Everyday(
      node,
    ).rooms()).where((r) => r.data['note'] != true);
    return rankShareCandidates([
      for (final p in persons)
        (
          target: ShareTarget.person(p),
          label: _plainName(p),
          time: recent[p] ?? 0,
        ),
      for (final room in rooms)
        (
          target: ShareTarget.group(room.object.space),
          label: '${room.data['name']}',
          time:
              node.store
                  .latestIn('room_item', '${room.data['room']}')
                  ?.created ??
              room.object.created,
        ),
    ]);
  }

  /// Whether [target] can still be written to: a friend or accepted
  /// conversation who is not blocked, or a group this device is in.
  Future<bool> shareTargetAvailable(ShareTarget target) async {
    if (!target.group) {
      return canChat(target.id) && !node.blocked.contains(target.id);
    }
    return (await Everyday(node).rooms()).any(
      (r) => r.object.space == target.id && r.data['note'] != true,
    );
  }

  /// The recent chats published as Android conversation shortcuts.
  Future<List<ShareShortcut>> shareShortcutChats() async {
    final chats = (await shareCandidates()).take(ShareShortcuts.limit);
    return [
      for (final c in chats)
        (
          target: c.target,
          label: c.label,
          // Cached per person in core.
          avatar: c.target.group ? null : node.avatars.of(c.target.id)?.bytes,
          avatarId: c.target.group ? null : node.avatars.of(c.target.id)?.id,
        ),
    ];
  }

  Widget shareAvatar(ShareTarget target) => target.group
      ? const CircleAvatar(child: Icon(Icons.group_outlined))
      : conversationAvatar(target.id, radius: 20);

  /// Shows the "Share to…" sheet for [share] and puts it where the person
  /// chooses. Dismissing the sheet asks before discarding the share.
  Future<void> chooseShareDestination(PendingShare share) async {
    final inbox = shareInbox;
    if (inbox == null) return;
    final chats = await shareCandidates();
    final wall = share.files.isEmpty && share.text.trim().isNotEmpty;
    while (mounted) {
      final context = await shareContext();
      if (context == null || !context.mounted) {
        inbox.release(share);
        return;
      }
      final choice = await showModalBottomSheet<ShareChoice>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => ShareSheet(
          share: share,
          chats: chats,
          avatar: shareAvatar,
          wall: wall,
        ),
      );
      if (!mounted || !context.mounted) return;
      switch (choice) {
        case null:
          final discard = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Discard this share?'),
              content: const Text(
                'Nothing has been saved or sent. Discarding removes the '
                'shared text and files from OurNet.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Choose again'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Discard'),
                ),
              ],
            ),
          );
          if (discard != true) continue;
          await inbox.ack(share);
          notice('Share discarded');
          return;
        case ShareChoiceNotes():
          try {
            await inbox.saveToNotes(share);
          } catch (e) {
            inbox.release(share);
            notice('Could not save to Notes: $e');
          }
          return;
        case ShareChoiceWall():
          if (await postShareToWall(context, share)) return;
        case ShareChoiceChat(:final target):
          await stageShare(share, target);
          return;
      }
    }
  }

  /// Lets the person edit [share]'s text and post it on their own wall.
  /// False when they cancelled or posting failed.
  Future<bool> postShareToWall(BuildContext context, PendingShare share) async {
    final field = TextEditingController(text: share.text.trim());
    var audience = WallAudience.friends;
    final post = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Post on your wall'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: field,
                  minLines: 3,
                  maxLines: 8,
                  maxLength: Walls.maxText,
                  autofocus: true,
                ),
                SegmentedButton<WallAudience>(
                  segments: const [
                    ButtonSegment(
                      value: WallAudience.friends,
                      icon: Icon(Icons.people_outline),
                      label: Text('Friends'),
                    ),
                    ButtonSegment(
                      value: WallAudience.public,
                      icon: Icon(Icons.public),
                      label: Text('Public'),
                    ),
                  ],
                  selected: {audience},
                  onSelectionChanged: (s) =>
                      setDialogState(() => audience = s.first),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Back'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Post'),
            ),
          ],
        ),
      ),
    );
    final text = field.text;
    if (post != true) return false;
    try {
      await wallFeed.publish(text, audience: audience);
    } catch (e) {
      notice('Could not post: $e');
      return false;
    }
    await shareInbox?.ack(share);
    _wallRefresh.schedule();
    notice('Posted on your wall');
    return true;
  }

  /// Opens [target]'s chat with [share]'s text in the composer and its
  /// files waiting above it, to go when the person presses send. A share
  /// with nothing in it (a launcher shortcut) only opens the chat.
  Future<void> stageShare(PendingShare share, ShareTarget target) async {
    final inbox = shareInbox;
    if (inbox == null) return;
    if (target.group) {
      await openGroup(target.id);
    } else {
      openConversation(target.id);
    }
    if (!mounted) return;
    final room = openRoom;
    final opened = target.group
        ? room?.object.space == target.id
        : contact == target.id && tab == Destination.messages;
    if (!opened) {
      notice('That conversation is not available');
      if (share.isEmpty) {
        await inbox.ack(share);
      } else {
        shareQueue.add(share);
        unawaited(presentShares());
      }
      return;
    }
    if (share.isEmpty) {
      await inbox.ack(share);
      return;
    }
    final previous = stagedShares[target.key];
    if (previous != null && previous.id != share.id) {
      // Only one share waits in a composer; the earlier one is asked about.
      shareQueue.add(previous);
      unawaited(presentShares());
    }
    final text = share.text.trim();
    if (text.isNotEmpty && !inbox.done(share, 'text')) {
      final key = target.group
          ? 'notes/${room!.object.id}'
          : 'message/${target.id}';
      final controller = target.group ? inboxComposer : composer;
      final active =
          (target.group ? notesComposerContext : composerContext) == key;
      final current = active
          ? controller.value
          : drafts[key] ?? TextEditingValue.empty;
      // Not twice when the same share is staged again after a restart.
      if (!current.text.contains(text)) {
        final joined = current.text.trim().isEmpty
            ? text
            : '${current.text.trimRight()}\n$text';
        final value = TextEditingValue(
          text: joined,
          selection: TextSelection.collapsed(offset: joined.length),
        );
        drafts[key] = value;
        if (active) {
          controller.value = value;
        } else {
          draftStore.put(
            key,
            joined,
            (e) => notice('Could not save draft: $e'),
          );
        }
      }
    }
    update(() => stagedShares[target.key] = share);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) (target.group ? inboxFocus : composerFocus).requestFocus();
    });
  }

  /// The files staged in [target]'s composer, above the field, with a way
  /// to drop them. Null when none are.
  Widget? stagedShareBar(BuildContext context, ShareTarget target) {
    final share = stagedShares[target.key];
    if (share == null || share.files.isEmpty) return null;
    final waiting = [
      for (final (i, f) in share.files.indexed)
        if (shareInbox?.done(share, '$i') != true) f.name,
    ];
    if (waiting.isEmpty) return null;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 0, 0),
      child: Row(
        children: [
          Icon(Icons.attach_file, size: 20, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              waiting.length == 1
                  ? '${waiting.first} · press send to share'
                  : '${waiting.length} files · press send to share · '
                        '${waiting.join(', ')}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: scheme.primary),
            ),
          ),
          IconButton(
            tooltip: 'Remove shared files',
            onPressed: () => unawaited(discardStagedShare(target)),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  /// Drops the share staged in [target]'s composer. Its text stays in the
  /// composer, where the person can delete it.
  Future<void> discardStagedShare(ShareTarget target) async {
    final share = stagedShares[target.key];
    if (share == null) return;
    update(() => stagedShares.remove(target.key));
    try {
      await shareInbox?.ack(share);
    } catch (e) {
      notice('Could not remove the shared files: $e');
    }
  }

  /// [share] has gone to [target]: removes it from the composer and from
  /// Android's queue.
  Future<void> finishStagedShare(ShareTarget target, PendingShare share) async {
    if (stagedShares[target.key]?.id == share.id) {
      update(() => stagedShares.remove(target.key));
    }
    try {
      await shareInbox?.ack(share);
    } catch (e) {
      notice('Sent; could not clear the share: $e');
    }
  }

  /// Sends the files staged for [recipient], the composer's text going with
  /// the first as its caption. Each file is checkpointed, so pressing send
  /// again after a failure sends only what is left.
  Future<void> sendSharedFiles(String recipient, PendingShare share) async {
    final inbox = shareInbox;
    if (inbox == null || attachProgress.containsKey(recipient)) return;
    final target = ShareTarget.person(recipient);
    final draftKey = composerContext;
    final caption = draftKey == 'message/$recipient' ? composer.text : '';
    var captioned = caption.trim().isEmpty;
    final left = [
      for (final (i, f) in share.files.indexed)
        if (!inbox.done(share, '$i')) (index: i, file: f),
    ];
    try {
      for (final (n, item) in left.indexed) {
        update(
          () => attachProgress[recipient] = left.length == 1
              ? 'Sending ${item.file.name}…'
              : 'Sending ${n + 1} of ${left.length} · ${item.file.name}',
        );
        await files.publish(
          item.file.path,
          name: item.file.name,
          audience: [recipient],
          text: captioned ? '' : caption,
          via: messageHelpers(node, recipient),
        );
        inbox.mark(share, '${item.index}');
        if (!captioned) {
          captioned = true;
          inbox.mark(share, 'text');
          try {
            await finishDraft(draftKey, caption);
          } catch (e) {
            notice('Sent; could not update draft: $e');
          }
        }
      }
      update(() => attachProgress.remove(recipient));
      await finishStagedShare(target, share);
    } catch (e) {
      update(() => attachProgress.remove(recipient));
      notice('Not sent: $e · Press send to try again');
    }
  }

  /// Sends the composer's text and the files staged for [room]'s group.
  /// Each part is checkpointed, so pressing send again after a failure sends
  /// only what is left.
  Future<void> sendSharedToGroup(
    EverydayItem room,
    String draftKey,
    PendingShare share,
  ) async {
    final inbox = shareInbox;
    if (inbox == null) return;
    final target = ShareTarget.group(room.object.space);
    final id = room.object.id;
    final submitted = inboxComposer.text;
    final text = submitted.trim();
    if (text.isNotEmpty) {
      await Everyday(node).write({
        'type': 'note',
        'text': text,
        'sent': DateTime.now().millisecondsSinceEpoch,
        'reply': ?groupReply[id],
      }, room: room);
      update(() => groupReply.remove(id));
      inbox.mark(share, 'text');
      await finishDraft(draftKey, submitted, notes: true);
    }
    for (final (i, f) in share.files.indexed) {
      if (inbox.done(share, '$i')) continue;
      await addEverydayFile(f.path, name: f.name, room: room);
      inbox.mark(share, '$i');
    }
    await finishStagedShare(target, share);
    await refreshGroupChat();
    if (mounted) update(() {});
  }
}
