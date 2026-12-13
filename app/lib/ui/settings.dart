part of 'app.dart';

extension _SettingsPages on _OurNetAppState {
  Widget profile(BuildContext context) => ListView(
    children: [
      Row(
        children: [
          profilePicture(context),
          const SizedBox(width: 20),
          Expanded(
            child: Text(
              name(node.person),
              style: Theme.of(context).textTheme.headlineLarge,
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton(
            onPressed: () => act(() async {
              final value = await ask(
                context,
                'Display name',
                initial: name(node.person),
              );
              if (value != null && value.isNotEmpty) {
                await node.publish('profile', {
                  'name': value,
                }, space: '_identity');
              }
            }),
            child: const Text('Edit display name'),
          ),
          OutlinedButton.icon(
            onPressed: () => openWall(node.person),
            icon: const Icon(Icons.article_outlined),
            label: const Text('Your posts'),
          ),
          OutlinedButton(
            onPressed: savingAvatar
                ? null
                : () => unawaited(changeAvatar(context)),
            child: Text(
              node.avatars.of(node.person) == null
                  ? 'Add a picture'
                  : 'Change picture',
            ),
          ),
        ],
      ),
      const SizedBox(height: 24),
      const Text('Persistent person identity'),
      SelectableText(node.person),
      const SizedBox(height: 16),
      const Text('This device'),
      SelectableText(node.identity.device),
      const SizedBox(height: 16),
      const Text(
        'Your signing and encryption secrets are stored in the operating system vault, separately from the content database.',
      ),
      const SizedBox(height: 24),
      Text('Devices', style: Theme.of(context).textTheme.titleLarge),
      const Text(
        'Calls from your linked devices answer automatically while OurNet is running. '
        'Video calls turn on the camera and microphone; voice calls turn on the microphone.',
      ),
      if (node.store.count == 0 && node.identity.root != null)
        TextButton(
          onPressed: () => runApp(SetupApp(node: node)),
          child: const Text(
            'Connect this empty profile to my existing profile',
          ),
        ),
      const SizedBox(height: 12),
      if (node.identity.holdsRoot)
        FilledButton.icon(
          onPressed: () => act(() async {
            final root = await unlockRoot(context, node);
            if (root == null || !context.mounted) return;
            unawaited(
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AddDevicePage(network: network, root: root),
                ),
              ),
            );
          }),
          icon: const Icon(Icons.add_to_photos_outlined),
          label: const Text('Add device'),
        )
      else
        const Text(
          'This device cannot add or remove devices. Use one of yours that can.',
        ),
      RecoveryPhraseCard(node: node, deviceLabel: deviceLabel),
      ...newDeviceBanners(context),
      ListTile(
        leading: const Icon(Icons.devices),
        title: Text(deviceLabel(node.identity.certificate)),
        subtitle: Text(
          ['This device', ?addedText(node.identity.device)].join(' · '),
        ),
        onTap: () =>
            unawaited(showDeviceDetails(context, node.identity.certificate)),
      ),
      ...node.contacts.values
          .where(
            (c) => c.person == node.person && !node.revoked.contains(c.device),
          )
          .map(
            (c) => ListTile(
              leading: const Icon(Icons.devices),
              title: Text(deviceLabel(c)),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DeviceHealthText(network: network, device: c.device),
                  // A device nobody has heard from is probably gone, and
                  // still able to read what arrives for this person.
                  if (quietText(c.device) case final quiet?)
                    Text(
                      '$quiet. If it is gone, remove its access.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  if (addedText(c.device) case final added?)
                    Text(added, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
              onTap: () => unawaited(showDeviceDetails(context, c)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (calls.isOwnDevice(c.device)) ...[
                    IconButton(
                      tooltip: 'Call device (auto-answer)',
                      icon: const Icon(Icons.call),
                      onPressed: calls.phase != 'idle'
                          ? null
                          : () => callAct(() async {
                              if (!network.running) await network.start();
                              await calls.call(c.device);
                            }),
                    ),
                    IconButton(
                      tooltip: 'Video call device (auto-answer)',
                      icon: const Icon(Icons.videocam),
                      onPressed: calls.phase != 'idle'
                          ? null
                          : () => callAct(() async {
                              if (!network.running) await network.start();
                              await calls.call(c.device, video: true);
                            }),
                    ),
                  ],
                  IconButton(
                    tooltip: 'Share your history with this device',
                    icon: const Icon(Icons.history),
                    onPressed: () => act(() => shareHistoryWith(c)),
                  ),
                  if (node.identity.holdsRoot)
                    IconButton(
                      tooltip: 'Remove device access',
                      icon: const Icon(Icons.phonelink_erase),
                      onPressed: () =>
                          act(() => removeDeviceAccess(context, c)),
                    ),
                ],
              ),
            ),
          ),
      // Removals themselves are kept, or a removed device would be learned
      // again from others; clearing only stops listing them.
      if (node.contacts.values
              .where(
                (c) =>
                    c.person == node.person &&
                    node.revoked.contains(c.device) &&
                    !clearedRemoved.contains(c.device),
              )
              .toList()
          case final removed when removed.isNotEmpty)
        ExpansionTile(
          leading: const Icon(Icons.block),
          title: Text('Removed devices (${removed.length})'),
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => update(
                  () => node.store.set('clearedRemoved', [
                    ...clearedRemoved,
                    for (final c in removed) c.device,
                  ]),
                ),
                icon: const Icon(Icons.clear_all),
                label: const Text('Clear list'),
              ),
            ),
            for (final c in removed)
              ListTile(
                leading: const Icon(Icons.block),
                title: Text(deviceLabel(c)),
                subtitle: Text(
                  [removedText(c.device), ?addedText(c.device)].join(' · '),
                ),
                onTap: () => unawaited(showDeviceDetails(context, c)),
              ),
          ],
        ),
    ],
  );

  /// This person's picture on their profile page: tap to change it.
  Widget profilePicture(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final has = node.avatars.of(node.person) != null;
    return Tooltip(
      message: has ? 'Change picture' : 'Add a picture',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: savingAvatar ? null : () => unawaited(changeAvatar(context)),
        child: Stack(
          alignment: Alignment.center,
          children: [
            conversationAvatar(node.person, radius: 40),
            if (savingAvatar)
              const SizedBox.square(
                dimension: 80,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
            Positioned(
              right: 0,
              bottom: 0,
              child: CircleAvatar(
                radius: 14,
                backgroundColor: scheme.primary,
                child: Icon(
                  Icons.photo_camera_outlined,
                  size: 16,
                  color: scheme.onPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Chooses, frames and publishes a new picture, or removes it. Its own
  /// progress shows on the picture; the rest of the app stays usable.
  Future<void> changeAvatar(BuildContext context) async {
    final AvatarChoice? choice;
    try {
      choice = await chooseAvatar(
        context,
        hasPicture: node.avatars.of(node.person) != null,
      );
    } catch (e) {
      notice('Images are unavailable: $e');
      return;
    }
    if (choice == null || !mounted) return;
    update(() => savingAvatar = true);
    try {
      final rgba = choice.rgba;
      if (rgba == null) {
        await node.avatars.clear();
      } else {
        await node.avatars.set(rgba, choice.edge, choice.edge);
      }
    } catch (e) {
      notice('Could not save your picture: $e');
    } finally {
      if (mounted) update(() => savingAvatar = false);
    }
  }

  /// Removed devices no longer listed; they stay removed.
  Set<String> get clearedRemoved => {
    ...?(node.store.setting('clearedRemoved') as List?)?.cast<String>(),
  };

  /// Asks for the storage limit and the level that warns before it.
  Future<void> editStorageLimits(BuildContext context) => act(() async {
    final limit = await ask(
      context,
      'Storage limit (GB)',
      initial: gigabytesText(node.store.storageLimit),
    );
    if (limit == null || !context.mounted) return;
    final warning = await ask(
      context,
      'Warn when storage passes (GB)',
      initial: gigabytesText(node.store.storageWarning),
    );
    if (warning == null) return;
    final limitBytes = gigabytes(limit);
    final warningBytes = gigabytes(warning);
    if (limitBytes == null || warningBytes == null) {
      throw StateError('Enter sizes in GB, greater than 0');
    }
    node.store.set('storageLimit', limitBytes);
    node.store.set('storageWarning', warningBytes);
    update(() {});
  });

  void openDiagnostics(BuildContext context) {
    var copying = false;
    String? error;
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => StatefulBuilder(
            builder: (context, setPageState) => Scaffold(
              appBar: AppBar(
                title: const Text('Diagnostics'),
                actions: [
                  IconButton(
                    tooltip: 'Refresh status',
                    onPressed: () => setPageState(() {}),
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const ListTile(
                    title: Text('OurNet $appVersion'),
                    subtitle: Text('Build $buildId'),
                  ),
                  ListTile(
                    title: const Text('Network'),
                    subtitle: Text(
                      '${network.running ? "Running" : "Stopped"} · ${network.local ? "Local mode" : "Internet mode"}\n'
                      '${network.relays.where((r) => r.connected).length} relays connected',
                    ),
                  ),
                  ListTile(
                    title: const Text('Stored items and devices'),
                    subtitle: Text(
                      '${node.store.count} items · ${node.contacts.length} devices',
                    ),
                  ),
                  ListTile(
                    title: const Text('Sync errors'),
                    subtitle: Text(
                      network.syncErrors.isEmpty
                          ? 'No device sync errors'
                          : network.syncErrors.entries
                                .map((e) => '${short(e.key)}: ${e.value}')
                                .join('\n'),
                    ),
                  ),
                  ListTile(
                    title: const Text('Offline drive'),
                    subtitle: Text(
                      driveSync.error ??
                          (driveSync.enabled ? 'Enabled' : 'Disabled'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Early test release: the encryption has not been independently audited. To report a problem, copy diagnostics and send them with a description of what happened. Message contents and keys are excluded.',
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      onPressed: copying
                          ? null
                          : () async {
                              setPageState(() {
                                copying = true;
                                error = null;
                              });
                              try {
                                await Clipboard.setData(
                                  ClipboardData(
                                    text: jsonEncode({
                                      'version': appVersion,
                                      'build': buildId,
                                      'platform': Platform.operatingSystem,
                                      'objects': node.store.count,
                                      'devices': node.contacts.length,
                                      'networkRunning': network.running,
                                      'sync': syncDiagnostics(network),
                                      'blockedPeople': node.blocked
                                          .map(short)
                                          .toList(),
                                      'history': await historyReport(node),
                                      'driveOffline': driveSync.enabled,
                                      'driveError': driveSync.error,
                                      'performance': performance.snapshot(),
                                    }, toEncodable: (Object? o) => '$o'),
                                  ),
                                );
                                notice(
                                  'Diagnostics copied; message contents and keys are excluded',
                                );
                              } catch (e) {
                                if (context.mounted) {
                                  setPageState(
                                    () => error =
                                        'Could not copy diagnostics: $e',
                                  );
                                }
                              } finally {
                                if (context.mounted) {
                                  setPageState(() => copying = false);
                                }
                              }
                            },
                      icon: copying
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.copy),
                      label: Text(
                        copying ? 'Preparing diagnostics…' : 'Copy diagnostics',
                      ),
                    ),
                  ),
                  if (error != null) Text(error!),
                  const SizedBox(height: 24),
                  Text(
                    'Recent network activity',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (network.events.isEmpty) const Text('No recent activity'),
                  for (final event in network.events.take(30))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: SelectableText(event),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Settings, or those matching [settingsSearch] while it is open.
  Widget settings(BuildContext context) {
    final entries = settingsEntries(context);
    if (!settingsSearching) return ListView(children: entries);
    final terms = settingsSearch.text.trim().toLowerCase().split(RegExp(r'\s+'))
      ..removeWhere((t) => t.isEmpty);
    final found = terms.isEmpty
        ? entries
        : [
            for (final entry in entries)
              if (settingWords(entry) case final words
                  when terms.every(words.contains))
                entry,
          ];
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: settingsSearch,
            autofocus: true,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Search settings',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => update(() {}),
          ),
        ),
        ...found,
        if (found.isEmpty)
          ListTile(
            leading: const Icon(Icons.search_off),
            title: const Text('No settings match'),
            subtitle: Text(
              'Search your notes, conversations and files for '
              '“${settingsSearch.text.trim()}” instead',
            ),
            onTap: () => update(() {
              search.text = settingsSearch.text.trim();
              tab = Destination.search;
              settingsSearching = false;
            }),
          ),
      ],
    );
  }

  /// The lowercase words a settings search matches [entry] by: a tile's
  /// title and subtitle. Dividers and the activity log match nothing.
  String settingWords(Widget entry) {
    String text(Widget? w) => switch (w) {
      Text(:final data?) => data,
      Text(:final textSpan?) => textSpan.toPlainText(),
      _ => '',
    };
    return switch (entry) {
      ListTile(:final title, :final subtitle) ||
      SwitchListTile(
        :final title,
        :final subtitle,
      ) => '${text(title)} ${text(subtitle)}',
      SpeechSettings() =>
        'voice notes transcription speech text whisper dictation',
      _ => '',
    }.toLowerCase();
  }

  List<Widget> settingsEntries(BuildContext context) => [
    ListTile(
      leading: const Icon(Icons.bug_report_outlined),
      title: const Text('OurNet $appVersion'),
      subtitle: const Text('Build $buildId · diagnostics and problem reports'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => openDiagnostics(context),
    ),
    ListTile(
      leading: node.avatars.of(node.person) == null
          ? const Icon(Icons.account_circle_outlined)
          : conversationAvatar(node.person, radius: 14),
      title: const Text('Profile and devices'),
      subtitle: const Text(
        'Your name, picture, linked devices and device access',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => update(() => tab = Destination.profile),
    ),
    ListTile(
      leading: const Icon(Icons.hub_outlined),
      title: const Text('Network and connections'),
      subtitle: const Text('Connection status, contacts and sync controls'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => update(() => tab = Destination.network),
    ),
    if (plugins != null)
      ListTile(
        leading: const Icon(Icons.extension_outlined),
        title: const Text('Plugins'),
        subtitle: Text(
          plugins!.installed.isEmpty
              ? 'Games, wikis and more, sandboxed'
              : plugins!.installed.map((p) => p.manifest.name).join(', '),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => update(() => tab = Destination.plugins),
      ),
    ListTile(
      leading: const Icon(Icons.block),
      title: const Text('Blocking'),
      subtitle: const Text(
        'Blocks and mutes, your public block lists and lists you follow',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              BlockingPage(node: node, name: name, setBlocked: setBlocked),
        ),
      ),
    ),
    ListTile(
      leading: const Icon(Icons.storage),
      title: const Text('Storage'),
      subtitle: Text(
        '${bytesText(node.store.storedBytes)} used · ${bytesText(node.store.storageLimit)} limit',
      ),
      onTap: () => update(() => tab = Destination.storage),
      trailing: const Icon(Icons.chevron_right),
    ),
    ListTile(
      leading: const Icon(Icons.insights),
      title: const Text('Network stats'),
      subtitle: const Text(
        'Live bandwidth, totals, per-device traffic and connection health',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => update(() => tab = Destination.stats),
    ),
    ListTile(
      leading: const Icon(Icons.archive_outlined),
      title: const Text('Save a backup'),
      subtitle: const Text(
        'Everything in this profile in one zip, with your keys sealed under a passphrase',
      ),
      onTap: () async {
        try {
          if (await saveBackup(context, node)) notice('Backup saved');
        } catch (e) {
          notice('Could not save the backup: $e');
        }
      },
    ),
    ListTile(
      leading: const Icon(Icons.unarchive_outlined),
      title: const Text('Restore from a backup'),
      subtitle: const Text('Replaces everything on this device'),
      onTap: () => restoreBackup(
        context,
        node,
        replacing: true,
        stopApp: network.stop,
      ).catchError((Object e) => notice('Could not restore: $e')),
    ),
    SwitchListTile(
      title: const Text('Compact spacing'),
      value: compact,
      onChanged: (value) {
        update(() => compact = value);
        node.store.set('compact', value);
      },
    ),
    SwitchListTile(
      title: const Text('Show remote session banner'),
      subtitle: const Text(
        'Show when a linked device is viewing or controlling this device. '
        'Hiding the banner leaves sharing running.',
      ),
      value: node.store.setting(remoteSessionBannerHiddenSetting) != true,
      onChanged: (value) => update(
        () => node.store.set(remoteSessionBannerHiddenSetting, !value),
      ),
    ),
    SwitchListTile(
      title: const Text('Show names in direct messages'),
      subtitle: const Text(
        'Put the sender\'s name above their messages, as in group chats.',
      ),
      value: showSenderNames,
      onChanged: (value) => update(() => node.store.set('chatNames', value)),
    ),
    ListTile(
      title: const Text('Accent colour'),
      subtitle: Wrap(
        spacing: 8,
        children: [
          for (final colour in [0xff137d72, 0xff365bd6, 0xff8654b5, 0xffb65d23])
            IconButton(
              tooltip: 'Use ${colour.toRadixString(16)} accent',
              onPressed: () {
                update(() => accent = colour);
                node.store.set('accent', colour);
              },
              icon: Icon(
                accent == colour ? Icons.check_circle : Icons.circle,
                color: Color(colour),
              ),
            ),
        ],
      ),
    ),
    SwitchListTile(
      title: const Text('Notifications'),
      subtitle: Text(
        Platform.isAndroid
            ? 'Messages, replies to you and forum activity. Choose which sound in Android settings.'
            : 'Messages, replies to you and forum activity.',
      ),
      value: notifications.enabled,
      onChanged: (v) => act(() async {
        await notifications.setEnabled(v);
        refresh();
      }),
    ),
    SwitchListTile(
      title: const Text('Show message text in notifications'),
      subtitle: const Text(
        'Off shows only who wrote. Android can also hide it on the lock screen.',
      ),
      value: notifications.previews,
      onChanged: notifications.enabled
          ? (v) => update(() => node.store.set('notificationPreviews', v))
          : null,
    ),
    SwitchListTile(
      title: const Text('Link previews'),
      subtitle: const Text(
        'When you send a web link, this device fetches its title and picture '
        'and sends them with the message, so friends never contact the site. '
        'The site sees your address.',
      ),
      value: linkPreviews.enabled,
      onChanged: (v) =>
          update(() => node.store.set(LinkPreviews.enabledSetting, v)),
    ),
    SwitchListTile(
      title: const Text('Typing indicators'),
      subtitle: const Text(
        'Let friends see when you are typing to them, and see when they are. '
        'Sent live only, to devices that are online.',
      ),
      value: typing.enabled,
      onChanged: (v) => update(() => node.store.set('typingIndicator', v)),
    ),
    if (CallNoiseSuppression.supported)
      SwitchListTile(
        title: const Text('Noise suppression in calls'),
        subtitle: const Text(
          'Filters background noise such as fans, traffic and typing out of '
          'your microphone, on this device. Takes effect straight away.',
        ),
        value: CallNoiseSuppression.enabled,
        onChanged: (v) => act(() async {
          await CallNoiseSuppression.set(node.store, v);
          refresh();
        }),
      ),
    SwitchListTile(
      title: const Text('Show public forums and chats to friends'),
      subtitle: const Text(
        'Friends can find the public forums and chats you follow under '
        'Browse. You can also turn it off for one forum or chat from its menu.',
      ),
      value: listings.enabled,
      onChanged: (v) => act(() async {
        await listings.setEnabled(v);
        refresh();
      }),
    ),
    const Divider(),
    SpeechSettings(speech: speech, notice: notice),
    ListTile(
      leading: const Icon(Icons.label_outline),
      title: const Text('Note labels'),
      subtitle: const Text(
        'Private to you and synced between your own devices',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        await manageLabels(context, notes.state, notice: notice);
        update(() {});
      },
    ),
    const Divider(),
    SwitchListTile(
      title: const Text('Dark appearance'),
      value: dark,
      onChanged: (v) {
        update(() => dark = v);
        node.store.set('dark', v);
      },
    ),
    ListTile(
      title: const Text('Network'),
      subtitle: Text(
        network.error ??
            'Internet mode uses iroh’s address lookup and relays. Local mode disables relays.',
      ),
      trailing: OutlinedButton(
        onPressed: () => act(
          network.running ? network.stop : () => network.start(local: true),
        ),
        child: Text(network.running ? 'Disconnect' : 'Connect locally'),
      ),
    ),
    SwitchListTile(
      title: const Text('Relay for friends'),
      subtitle: Text(
        '${network.friendRelaySupported ? network.relayStatus : 'Not available in this build'}. '
        'When two of your friends cannot connect directly, their devices can '
        'pass traffic through this one, up to 1 MB/s and 512 MB a day each. '
        'It stays end-to-end encrypted, but this device sees which of your '
        'friends talk to each other, when and how much; friends who relay for '
        'you see the same about you. Pauses on battery, metered networks and '
        'savers. On by default for computers, off for phones.',
      ),
      value: FriendRelayPolicy.enabled(
        node.store.setting(FriendRelayPolicy.setting),
      ),
      onChanged: network.friendRelaySupported
          ? (v) => act(() async {
              node.store.set(FriendRelayPolicy.setting, v);
              await network.refreshFriendRelay();
              refresh();
            })
          : null,
    ),
    if (friendRelayUsage(network) case final usage?)
      ListTile(
        leading: const Icon(Icons.swap_horiz),
        title: const Text('Friend relay use'),
        subtitle: Text(usage),
      ),
    ListTile(
      title: const Text('Relays'),
      subtitle: Text(
        [
          if (network.extraRelays.isNotEmpty)
            'Yours: ${relayHosts(network.extraRelays)}',
          'Built in: ${relayHosts(builtInRelays)}',
          'Used when devices can’t connect directly. Tap to add your own.',
        ].join('\n'),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => act(() async {
        final text = await ask(
          context,
          'Your own relays',
          initial: network.extraRelays.join('\n'),
          hint:
              'https://relay.example.com, one per line. The built-in '
              'relays are always used as well.',
          lines: 3,
        );
        if (text == null) return;
        final urls = [
          for (final line in text.split(RegExp(r'[\s,]+')))
            if (line.isNotEmpty) line,
        ];
        for (final url in urls) {
          if (Uri.tryParse(url)?.scheme case 'http' || 'https') continue;
          throw StateError('Not a relay URL: $url');
        }
        network.extraRelays = urls;
        if (network.running && !network.local) {
          await network.restart('relays changed');
        }
        refresh();
      }),
    ),
    if (Platform.isAndroid)
      SwitchListTile(
        title: const Text('Background sync'),
        subtitle: const Text(
          'Exchange with friends about every 15 minutes while OurNet is closed, so messages arrive without both of you having it open.',
        ),
        value: node.store.setting('backgroundSync') != false,
        onChanged: (v) => act(() async {
          await scheduleBackgroundSync(enabled: v);
          node.store.set('backgroundSync', v);
          refresh();
        }),
      ),
    if (Platform.isAndroid && shareShortcuts != null)
      SwitchListTile(
        title: const Text('Recent chats in the share menu'),
        subtitle: const Text(
          'Show your most recent chats, with names and pictures, at the top '
          'of Android\'s share menu and in OurNet\'s launcher shortcuts. '
          'Android and the launcher can see them while this is on.',
        ),
        value: shareShortcuts!.enabled,
        onChanged: (v) => act(() async {
          await shareShortcuts!.setEnabled(v);
          refresh();
        }),
      ),
    if (Platform.isAndroid && ownsProfile)
      SwitchListTile(
        title: const Text('Stay connected'),
        subtitle: const Text(
          'Keep a connection to friends open while OurNet is closed, so messages and calls arrive straight away. Without it, calls ring only while OurNet is open. Android shows a notification while it is on, and it uses more battery.',
        ),
        value: stayConnected,
        onChanged: node.store.setting('autoConnect') == false
            ? null
            : (v) => act(() async {
                node.store.set('stayConnected', v);
                await keepConnected(v);
                await checkConnectionService();
                refresh();
              }),
      ),
    if (Platform.isAndroid && wakeRegistration != null)
      SwitchListTile(
        title: const Text('Wake for friends’ messages'),
        subtitle: Text(
          [
            'Friends’ devices can wake OurNet through Google’s push service and ${Uri.parse(wakeRegistration!.server).host}, so their messages arrive soon without staying connected. Wakes carry no content: messages still come straight from friends.',
            if (node.store.setting('pushWake') != false &&
                !wakeRegistration!.registered)
              'Not available yet: this build has no push configuration, or the push server could not be reached.',
          ].join('\n'),
        ),
        value: node.store.setting('pushWake') != false,
        onChanged: (v) => act(() async {
          node.store.set('pushWake', v);
          await wakeRegistration!.refresh();
          refresh();
        }),
      ),
    if (Platform.isAndroid &&
        stayConnected &&
        serviceStatus?.batteryRestricted == true)
      ListTile(
        leading: const Icon(Icons.battery_alert_outlined),
        title: const Text('Battery optimisation may cut OurNet off'),
        subtitle: const Text(
          'With the screen off, this phone may stop OurNet or hold back its network, so messages and your location stop reaching friends. In OurNet’s settings, set Battery to Unrestricted.',
        ),
        trailing: OutlinedButton(
          onPressed: () => act(() async {
            if (!await openBatterySettings()) {
              notice('Open Android Settings › Apps › OurNet › Battery');
            }
          }),
          child: const Text('Open'),
        ),
      ),
    if (Platform.isAndroid &&
        stayConnected &&
        serviceStatus?.fullScreen == false)
      ListTile(
        leading: const Icon(Icons.phone_locked_outlined),
        title: const Text('Calls cannot wake the screen'),
        subtitle: const Text(
          'While the phone is locked, an incoming call only shows as a notification. Allow OurNet to show full-screen notifications to answer calls from the lock screen.',
        ),
        trailing: OutlinedButton(
          onPressed: () => act(() async {
            if (!await openFullScreenSettings()) {
              notice(
                'Open Android Settings › Apps › OurNet › Full screen notifications',
              );
            }
          }),
          child: const Text('Open'),
        ),
      ),
    if (Platform.isAndroid &&
        stayConnected &&
        serviceStatus != null &&
        !serviceStatus!.running)
      ListTile(
        leading: const Icon(Icons.cloud_off_outlined),
        title: const Text('Android stopped the connection'),
        subtitle: const Text(
          'OurNet is not staying connected in the background right now.',
        ),
        trailing: OutlinedButton(
          onPressed: () => act(checkConnectionService),
          child: const Text('Reconnect'),
        ),
      ),
    if (SystemTray.hosted)
      SwitchListTile(
        title: const Text('Keep running in the notification area'),
        subtitle: const Text(
          'Closing the window leaves OurNet connected to friends, so messages arrive and notify straight away. Quit from its icon.',
        ),
        value: keepInTray,
        onChanged: (v) => act(() async {
          node.store.set('keepInTray', v);
          await SystemTray.keep(v);
          refresh();
        }),
      ),
    if (SystemTray.supported && startsWithWindows != null)
      SwitchListTile(
        title: Text(
          Platform.isWindows ? 'Start with Windows' : 'Start when you sign in',
        ),
        subtitle: Text(
          SystemTray.hosted
              ? 'Open OurNet in the notification area when you sign in.'
              : 'Start OurNet in the background when you sign in. Open it from your apps.',
        ),
        value: startsWithWindows!,
        onChanged: (v) => act(() async {
          await SystemTray.setStartsWithWindows(v);
          update(() => startsWithWindows = v);
        }),
      ),
    ListTile(
      title: const Text('Call connectivity'),
      subtitle: const Text(
        'STUN/TURN servers as a JSON array. Unset uses public STUN servers (none in local mode); an empty array uses direct candidates only.',
      ),
      trailing: TextButton(
        onPressed: () => act(() async {
          final text = await ask(
            context,
            'ICE servers',
            initial: jsonEncode(
              node.store.setting('iceServers') ?? defaultIceServers,
            ),
            lines: 4,
          );
          if (text != null) {
            final servers = jsonDecode(text);
            if (servers is! List) throw StateError('Expected a JSON array');
            node.store.set('iceServers', servers);
          }
        }),
        child: const Text('Configure'),
      ),
    ),
    const Divider(),
    const ListTile(
      title: Text('Prototype limits'),
      subtitle: Text(
        'Files of any size · 128 evidence records per received item, about 60 hops. No guaranteed incoming calls while the mobile app is suspended.',
      ),
    ),
    const Padding(
      padding: EdgeInsets.all(16),
      child: Text(
        'Network activity',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
    ),
    ...network.events
        .take(30)
        .map(
          (e) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: SelectableText(e),
          ),
        ),
  ];
}

/// What this device relayed for friends and sent through them since the
/// network started, or null when neither happened.
String? friendRelayUsage(Network network) {
  final stats = network.friendRelayStats();
  if (stats == null) return null;
  var today = 0, senders = 0;
  for (final usage in (stats['senders'] as Map? ?? const {}).values) {
    final bytes = (usage as Map)['today'] as int? ?? 0;
    if (bytes > 0) senders++;
    today += bytes;
  }
  final sent = stats['sentBytes'] as int? ?? 0;
  final received = stats['receivedBytes'] as int? ?? 0;
  if (today == 0 && sent + received == 0) return null;
  return [
    if (today > 0)
      'Relayed ${bytesText(today)} today for $senders '
          'friend${senders == 1 ? '\'s device' : 's\' devices'}',
    if (sent + received > 0)
      'Through friends: ${bytesText(sent)} sent, ${bytesText(received)} received',
  ].join('\n');
}
