import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ournet_core/ournet_core.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/proof_checks.dart';

/// A person's accounts on other sites, in their details: see
/// [ExternalAccounts]. On your own details, also linking and unlinking.
class LinkedAccounts extends StatefulWidget {
  final Node node;
  final String person;
  final ProofChecks checks;
  const LinkedAccounts({
    super.key,
    required this.node,
    required this.person,
    required this.checks,
  });

  @override
  State<LinkedAccounts> createState() => _LinkedAccountsState();
}

class _LinkedAccountsState extends State<LinkedAccounts> {
  final _checking = <String>{};
  final _failed = <String, String>{};

  Node get node => widget.node;
  bool get me => widget.person == node.person;

  Future<void> _check(ExternalAccount a) async {
    setState(() {
      _checking.add(a.key);
      _failed.remove(a.key);
    });
    try {
      await widget.checks.check(widget.person, a);
    } catch (e) {
      _failed[a.key] = '$e';
    }
    if (mounted) setState(() => _checking.remove(a.key));
  }

  Future<void> _unlink(ExternalAccount a) async {
    await node.externalAccounts.unlink(a);
    if (mounted) setState(() {});
  }

  Future<void> _link() async {
    final linked = await showDialog<bool>(
      context: context,
      builder: (_) => _LinkDialog(node: node, checks: widget.checks),
    );
    if (linked == true && mounted) setState(() {});
  }

  Widget _status(ExternalAccount a, ThemeData theme) {
    if (_checking.contains(a.key)) {
      return const SizedBox.square(
        dimension: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    final site = a.site;
    if (site == null || !site.checkable) {
      return Tooltip(
        message:
            'This app can\'t check ${site?.label ?? a.platform} proofs. '
            'Open the profile to look for ${ExternalAccounts.proof(widget.person)}',
        child: const Icon(Icons.help_outline),
      );
    }
    return switch (widget.checks.last(widget.person, a)) {
      ProofStatus.verified => Tooltip(
        message: 'Proof found on ${site.label}',
        child: Icon(Icons.verified_outlined, color: theme.colorScheme.primary),
      ),
      ProofStatus.missing => Tooltip(
        message: 'No proof on ${site.label}: this may not be their account',
        child: Icon(Icons.gpp_bad_outlined, color: theme.colorScheme.error),
      ),
      _ => TextButton(
        onPressed: () => unawaited(_check(a)),
        child: const Text('Check'),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accounts = node.externalAccounts.of(widget.person);
    if (accounts.isEmpty && !me) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text('Linked accounts', style: theme.textTheme.titleSmall),
        for (final a in accounts)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.link),
            title: Text(a.handle),
            subtitle: Text(
              _failed[a.key] ?? a.site?.label ?? a.platform,
              style: _failed.containsKey(a.key)
                  ? TextStyle(color: theme.colorScheme.error)
                  : null,
            ),
            onTap: a.site == null
                ? null
                : () => unawaited(
                    launchUrl(
                      a.site!.profile(a.handle),
                      mode: LaunchMode.externalApplication,
                    ).catchError((Object _) => false),
                  ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _status(a, theme),
                if (me)
                  IconButton(
                    tooltip: 'Unlink',
                    icon: const Icon(Icons.link_off),
                    onPressed: () => unawaited(_unlink(a)),
                  ),
              ],
            ),
          ),
        if (me)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => unawaited(_link()),
              icon: const Icon(Icons.add_link),
              label: const Text('Link an account'),
            ),
          ),
      ],
    );
  }
}

/// Choose a site and handle, put the proof in the profile there, then
/// check and link.
class _LinkDialog extends StatefulWidget {
  final Node node;
  final ProofChecks checks;
  const _LinkDialog({required this.node, required this.checks});

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  var _site = ExternalPlatform.github;
  final _handle = TextEditingController();
  String? _message;
  var _busy = false;

  /// Set after a check found no proof, so the next press links anyway.
  var _anyway = false;

  String get _proof => ExternalAccounts.proof(widget.node.person);

  @override
  void dispose() {
    _handle.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final handle = _site.normalise(_handle.text);
    if (handle == null) {
      setState(() => _message = 'That isn\'t a ${_site.label} handle');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (_site.checkable && !_anyway) {
        final account = ExternalAccount(_site.id, handle, '', 0);
        final status = await widget.checks.check(widget.node.person, account);
        if (status != ProofStatus.verified) {
          setState(() {
            _busy = false;
            _anyway = true;
            _message =
                'The proof isn\'t on that profile yet. Sites can take a '
                'minute to update. Check again, or link it anyway: '
                'it shows as unverified until the proof is there.';
          });
          return;
        }
      }
      await widget.node.externalAccounts.link(_site, handle);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() {
        _busy = false;
        _message = 'Could not check: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Link an account'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButton<ExternalPlatform>(
              value: _site,
              isExpanded: true,
              items: [
                for (final p in ExternalPlatform.all)
                  DropdownMenuItem(value: p, child: Text(p.label)),
              ],
              onChanged: _busy
                  ? null
                  : (p) => setState(() {
                      _site = p!;
                      _anyway = false;
                      _message = null;
                    }),
            ),
            TextField(
              controller: _handle,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: switch (_site.id) {
                  'mastodon' => 'Account (name@instance)',
                  'bluesky' => 'Handle (name.bsky.social)',
                  _ => 'Username',
                },
              ),
              onChanged: (_) => setState(() => _anyway = false),
            ),
            const SizedBox(height: 16),
            Text('Put this in ${_site.proofPlace}:'),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    _proof,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Copy',
                  icon: const Icon(Icons.copy),
                  onPressed: () =>
                      unawaited(Clipboard.setData(ClipboardData(text: _proof))),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _site.checkable
                  ? 'Anyone can then see that this account is you. '
                        'The app checks the proof before linking.'
                  : 'Anyone can then see that this account is you. '
                        'This app can\'t check ${_site.label} proofs yet, so '
                        'the link shows as unchecked.',
              style: theme.textTheme.bodySmall,
            ),
            if (_message case final m?) ...[
              const SizedBox(height: 8),
              Text(m, style: TextStyle(color: theme.colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        if (_anyway)
          TextButton(
            onPressed: _busy
                ? null
                : () {
                    setState(() => _anyway = false);
                    unawaited(_submit());
                  },
            child: const Text('Check again'),
          ),
        FilledButton(
          onPressed: _busy ? null : () => unawaited(_submit()),
          child: Text(
            _anyway
                ? 'Link anyway'
                : _site.checkable
                ? 'Check and link'
                : 'Link',
          ),
        ),
      ],
    );
  }
}
