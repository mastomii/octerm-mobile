import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../app_state.dart';
import '../main.dart';
import '../sync/crypto.dart';
import '../sync/sync.dart';
import '../theme.dart';
import 'dialogs.dart';
import 'motion.dart';
import 'widgets.dart';

String _defaultName() => Platform.isIOS ? 'iPhone' : 'Android phone';

/// Cloud sync: the same encrypted sync as Octerm on the computer.
class SyncPage extends StatefulWidget {
  const SyncPage({super.key});

  @override
  State<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends State<SyncPage> {
  bool renewing = false;

  @override
  void initState() {
    super.initState();
    final s = AppScope.read(context);
    if (s.sync != null) s.loadDevices();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Sync')),
      body: FadeSwap(id: s.sync == null, child: s.sync == null ? _off(context) : _on(context)),
    );
  }

  // --- off ---------------------------------------------------------------------------------

  Widget _off(BuildContext context) {
    final p = Pal.of(context);
    Widget step(String n, String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.accentSoft, shape: BoxShape.circle),
              child: Text(n, style: TextStyle(color: p.accent, fontWeight: FontWeight.w600, fontSize: 13)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: p.text)),
                const SizedBox(height: 2),
                Text(body, style: TextStyle(color: p.dim, fontSize: 13, height: 1.35)),
              ]),
            ),
          ]),
        );
    return ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 32), children: [
      IconBox(Icons.sync_rounded, color: p.accent, size: 56),
      const SizedBox(height: 16),
      Text('Your servers on every device', style: TextStyle(fontFamily: 'SpaceGrotesk', fontSize: 22, fontWeight: FontWeight.w600, color: p.text)),
      const SizedBox(height: 6),
      Text(
        'Servers, groups, keys, snippets, tunnels and trusted fingerprints stay the same on this phone and on Octerm on your computer. '
        'Everything is encrypted on the device before it leaves; the sync server only sees sealed blobs.',
        style: TextStyle(color: p.dim, height: 1.4),
      ),
      const SizedBox(height: 22),
      step('1', 'Set up sync on the computer', 'In Octerm on your computer: Sync → Turn on sync. It runs on your own Cloudflare account.'),
      step('2', 'Add this phone', 'On your main device choose Add a device. Scan the code it shows, or type the server and pairing code.'),
      step('3', 'Check the numbers', 'Both screens show the same six digits. Approve on the main device.'),
      const SizedBox(height: 10),
      FilledButton.icon(
        onPressed: () => _scan(context),
        icon: const Icon(Icons.qr_code_scanner_rounded),
        label: const Text('Scan the pairing code'),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const JoinPage())),
        icon: const Icon(Icons.keyboard_rounded),
        label: const Text('Type the code instead'),
      ),
      const SizedBox(height: 10),
      TextButton.icon(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const JoinPage(recover: true))),
        icon: const Icon(Icons.key_rounded, size: 18),
        label: const Text('Lost every device? Use the recovery key'),
      ),
    ]);
  }

  Future<void> _scan(BuildContext context) async {
    final raw = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScanPage()));
    if (raw == null || !context.mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => JoinPage(invite: raw)));
  }

  // --- on ----------------------------------------------------------------------------------

  Widget _on(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final st = s.sync!;
    final (pulled, pushed) = s.syncLast;
    final status = s.syncBusy
        ? 'Syncing…'
        : s.syncError.isNotEmpty
            ? 'Sync failed'
            : st.lastOk > 0
                ? 'Synced ${ago(st.lastOk)}'
                : 'Waiting for the first sync';
    final detail = s.syncError.isNotEmpty
        ? s.syncError
        : (st.lastOk > 0 && (pulled + pushed) > 0 ? 'Last time: $pulled in, $pushed out' : 'Changes sync within seconds; otherwise every minute.');
    return RefreshIndicator(
      onRefresh: () async {
        await s.syncNow();
        await s.loadDevices();
      },
      child: ListView(padding: const EdgeInsets.only(top: 8, bottom: 32), children: [
        Tile(
          child: Row(children: [
            IconBox(s.syncError.isNotEmpty ? Icons.sync_problem_rounded : Icons.cloud_done_rounded, color: s.syncError.isNotEmpty ? p.red : p.accent, size: 44),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(status, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                const SizedBox(height: 2),
                Text(detail, style: TextStyle(color: s.syncError.isNotEmpty ? p.red : p.dim, fontSize: 12.5)),
                const SizedBox(height: 4),
                Text('Server: ${shortServer(st.url)}', style: TextStyle(color: p.faint, fontSize: 12, fontFamily: 'CascadiaMono')),
              ]),
            ),
            s.syncBusy
                ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                : IconButton(tooltip: 'Sync now', onPressed: s.syncNow, icon: const Icon(Icons.sync_rounded)),
          ]),
        ),
        if (s.syncDevicesLoaded && s.syncServerVersion > 0 && s.syncServerVersion < AppState.syncWantVersion)
          Tile(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.system_update_alt_rounded, color: p.amber),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'To rotate the vault key, update the sync server from Octerm on your computer: Settings → Sync → Update sync server.',
                  style: TextStyle(color: p.dim, fontSize: 13, height: 1.4),
                ),
              ),
            ]),
          ),
        const SectionLabel('Devices'),
        AnimatedSize(
          duration: Motion.medium,
          curve: Motion.curve,
          alignment: Alignment.topCenter,
          child: Column(children: [
            if (s.syncDevicesFailed || (s.syncDevicesLoaded && s.syncDevices.isEmpty))
              Tile(
                child: Row(children: [
                  Expanded(child: Text(s.syncDevicesFailed ? 'Could not load devices.' : 'No devices listed.')),
                  TextButton(onPressed: s.loadDevices, child: Text(s.syncDevicesFailed ? 'Retry' : 'Refresh')),
                ]),
              )
            else if (!s.syncDevicesLoaded)
              const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
            else
              for (final (i, d) in s.syncDevices.indexed) Entrance(key: ValueKey(d.id), index: i, child: _device(context, d, me: d.id == st.deviceId, iAmMain: s.syncIsMain, hasMain: s.syncMain != null)),
          ]),
        ),
        if (s.syncDevicesLoaded && s.syncMain != null && !s.syncIsMain)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              'Only the main device, ${s.syncMain!.name}, can add or remove devices or make a new recovery key, and no other device can remove it. Lost it? Make this phone the main device with your recovery key.',
              style: TextStyle(color: p.dim, fontSize: 12.5, height: 1.4),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: OutlinedButton.icon(
            // Adding a device hands over the vault key, so only the main device does it (the server
            // refuses the others too).
            onPressed: s.syncDevicesLoaded && s.syncIsMain ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddDevicePage())) : null,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add a device'),
          ),
        ),
        if (s.syncServerVersion >= 6)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 8, children: [
              if (s.syncIsMain) OutlinedButton(onPressed: s.syncBusy ? null : () => _vault(context, ''), child: const Text('Rotate vault key')),
              TextButton(onPressed: s.syncBusy ? null : () => _vault(context, null), child: const Text('Unlock vault key')),
            ]),
          ),
        const SectionLabel('Recovery key'),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Text(
            'If you lose every device, the recovery key brings your data back on a new one. It was shown when sync was set up. Lost it? Make a new one; the old key stops working.',
            style: TextStyle(color: p.dim, fontSize: 13, height: 1.4),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: OutlinedButton(
            onPressed: renewing || !s.syncIsMain ? null : () => _renew(context),
            child: Text(renewing ? 'Making a new key…' : 'Make a new recovery key'),
          ),
        ),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextButton(
            style: TextButton.styleFrom(foregroundColor: p.red),
            onPressed: () => _turnOff(context),
            child: const Text('Turn off sync on this phone'),
          ),
        ),
      ]),
    );
  }

  Widget _device(BuildContext context, SyncDevice d, {required bool me, required bool iAmMain, required bool hasMain}) {
    final p = Pal.of(context);
    return Tile(
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      child: Row(children: [
        Icon(me ? Icons.smartphone_rounded : deviceIcon(d.name), color: me ? p.accent : p.dim),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(me ? '${d.name} (this phone)' : d.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            if (d.main)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: p.amber.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(6)),
                  child: Text('Main device', style: TextStyle(color: p.amber, fontSize: 11.5, fontWeight: FontWeight.w600)),
                ),
              ),
            // The server notes "seen" at most every five minutes, so this phone would look idle.
            Text(me ? 'Active now' : (d.seen > 0 ? 'Last seen ${ago(d.seen)}' : 'Added ${ago(d.created)}'), style: TextStyle(color: p.dim, fontSize: 12.5)),
          ]),
        ),
        if (iAmMain && !me)
          PopupMenuButton<String>(
            tooltip: 'Device actions',
            onSelected: (v) => v == 'remove' ? _remove(context, d) : _makeMain(context, d),
            itemBuilder: (_) => [
              if (hasMain) const PopupMenuItem(value: 'main', child: ListTile(leading: Icon(Icons.shield_outlined), title: Text('Make this the main device'))),
              PopupMenuItem(value: 'remove', child: ListTile(leading: Icon(Icons.remove_circle_outline_rounded, color: p.red), title: Text('Remove from sync', style: TextStyle(color: p.red)))),
            ],
          )
        else if (me && !d.main && hasMain)
          TextButton.icon(onPressed: () => _makeMain(context, d), icon: const Icon(Icons.shield_outlined, size: 18), label: const Text('Make main')),
      ]),
    );
  }

  Future<void> _makeMain(BuildContext context, SyncDevice d) async {
    final s = AppScope.read(context);
    final current = s.syncMain?.name ?? '';
    final ok = await showAppDialog<bool>(context: context, builder: (_) => _MakeMainDialog(device: d, current: current));
    if (ok == true && context.mounted) toast(context, '${d.name} is now the main device.');
  }

  Future<void> _remove(BuildContext context, SyncDevice d) => _vault(context, d.id, name: d.name);

  Future<void> _vault(BuildContext context, String? target, {String? name}) async {
    final s = AppScope.read(context);
    if (s.syncServerVersion < 6) {
      toast(context, 'Update the sync server from your computer first.');
      return;
    }
    final ok = await showAppDialog<bool>(context: context, builder: (_) => _MakeMainDialog(vault: true, target: target, current: name ?? ''));
    if (ok == true && context.mounted) toast(context, 'Vault key updated.');
  }

  Future<void> _renew(BuildContext context) async {
    final s = AppScope.read(context);
    if (!await confirm(context, title: 'Make a new recovery key?', body: 'The old recovery key stops working.', action: 'Make new key', danger: false)) return;
    setState(() => renewing = true);
    try {
      final secret = await renewRecovery(s.sync!.worker, s.sync!.key);
      if (context.mounted) await showRecoveryKey(context, SyncCrypto.recoveryText(secret));
    } catch (e) {
      if (context.mounted) toast(context, '$e');
    } finally {
      if (mounted) setState(() => renewing = false);
    }
  }

  Future<void> _turnOff(BuildContext context) async {
    final s = AppScope.read(context);
    if (s.syncMain?.id == s.sync?.deviceId && s.syncDevices.length > 1) {
      await showAppDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('This is the main device'),
          content: const Text(
            'The main device removes devices and makes recovery keys, so it is the last one to leave. Make another device the main device first: tap ⋮ next to it under Devices. That takes your recovery key.',
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
      return;
    }
    if (!await confirm(context, title: 'Turn off sync?', body: 'This phone leaves sync. Everything on it stays here, and your other devices keep syncing.', action: 'Turn off')) return;
    try {
      await s.turnSyncOff();
      if (context.mounted) toast(context, 'Sync is off on this phone. Your data here is kept.');
    } catch (e) {
      if (context.mounted) toast(context, e is SyncError ? e.message : 'Could not reach the sync server: $e');
    }
  }
}

/// Moves the main role to [device]. The recovery key proves the owner is asking.
class _MakeMainDialog extends StatefulWidget {
  final SyncDevice? device;
  final String current;
  final bool vault;
  final String? target;
  const _MakeMainDialog({this.device, required this.current, this.vault = false, this.target});

  @override
  State<_MakeMainDialog> createState() => _MakeMainDialogState();
}

class _MakeMainDialogState extends State<_MakeMainDialog> {
  final recovery = TextEditingController();
  bool busy = false;
  String error = '';

  Future<void> _go() async {
    final s = AppScope.read(context);
    final st = s.sync;
    if (st == null) return;
    if (recovery.text.trim().isEmpty) {
      setState(() => error = 'Enter your recovery key.');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      if (widget.vault) {
        await s.updateVault(recovery.text, widget.target);
      } else {
        await makeMain(st.worker, recovery.text, widget.device!.id);
      }
      await s.loadDevices();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is SyncError ? e.message : '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final name = widget.device?.name;
    final action = !widget.vault ? 'Make main device' : widget.target == null ? 'Unlock vault key' : widget.target!.isEmpty ? 'Rotate vault key' : 'Remove and rotate';
    final before = widget.current.isEmpty || widget.current == name ? '' : ' ${widget.current} stops being the main device.';
    return AlertDialog(
      scrollable: true,
      title: Text(!widget.vault ? 'Change the main device' : widget.current.isEmpty ? action : 'Remove ${widget.current}?'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          widget.vault
              ? widget.target == null
                  ? 'Resume sync without resetting local changes.'
                  : 'Sync pauses during rotation. Older devices may need an update and the recovery key. If interrupted, choose Rotate vault key again.'
              : '$name becomes the main device: the only one that can add or remove devices and make a new recovery key, and the one no other device can remove.$before',
          style: TextStyle(color: p.dim, height: 1.4),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: recovery,
          enabled: !busy,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          style: const TextStyle(fontFamily: 'CascadiaMono'),
          decoration: const InputDecoration(labelText: 'Recovery key', hintText: 'XXXX-XXXX-XXXX-…', helperText: 'The key you saved when sync was set up.'),
          onSubmitted: (_) => busy ? null : _go(),
        ),
        if (error.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(error, style: TextStyle(color: p.red)),
        ],
      ]),
      actions: [
        TextButton(onPressed: busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton.icon(
          onPressed: busy ? null : _go,
          icon: busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.shield_outlined, size: 18),
          label: Text(action),
        ),
      ],
    );
  }
}

Future<void> showRecoveryKey(BuildContext context, String text) {
  final p = Pal.of(context);
  return showAppDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: const Text('Save your recovery key'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('You need it only if you lose every device. Keep it somewhere safe, like a password manager.', style: TextStyle(color: p.dim, height: 1.4)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: p.control, borderRadius: BorderRadius.circular(10), border: Border.all(color: p.border)),
          child: SelectableText(text, style: TextStyle(fontFamily: 'CascadiaMono', fontSize: 16, height: 1.5, color: p.text)),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => copyText(ctx, text, 'Recovery key copied'), child: const Text('Copy')),
        FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('I saved it')),
      ],
    ),
  );
}

// --- scanning --------------------------------------------------------------------------------

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  bool done = false;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Scan the pairing code')),
      body: Stack(children: [
        MobileScanner(
          onDetect: (cap) {
            if (done) return;
            for (final b in cap.barcodes) {
              final v = b.rawValue ?? '';
              if (v.startsWith('octerm://pair?')) {
                done = true;
                Navigator.pop(context, v);
                return;
              }
            }
          },
          errorBuilder: (context, e) => EmptyState(
            icon: Icons.no_photography_rounded,
            title: 'The camera is not available',
            body: 'Allow camera access in the phone\'s settings, or type the code instead.',
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            margin: const EdgeInsets.all(20),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(color: p.window.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(12)),
            child: Text('Point the camera at the code on your main device (Sync → Add a device).', textAlign: TextAlign.center, style: TextStyle(color: p.text)),
          ),
        ),
      ]),
    );
  }
}

// --- joining ---------------------------------------------------------------------------------

/// Join with a pairing code (or scanned invite), or come back with the recovery key.
class JoinPage extends StatefulWidget {
  final String? invite;
  final bool recover;
  final Future<SyncState> Function(String, String, String, {required bool main}) restore;
  const JoinPage({super.key, this.invite, this.recover = false, this.restore = recoverSync});

  @override
  State<JoinPage> createState() => _JoinPageState();
}

class _JoinPageState extends State<JoinPage> {
  final server = TextEditingController();
  final code = TextEditingController();
  final recovery = TextEditingController();
  final name = TextEditingController(text: _defaultName());
  bool busy = false;
  String error = '';
  String check = '';
  // The route remains mounted during its exit animation.
  bool get cancelled => !mounted || ModalRoute.of(context)?.isActive != true;

  /// Restoring with the recovery key takes the main role by default, like on the computer: the
  /// usual reason to restore is that the old main device is gone.
  bool makeMain = true;

  @override
  void initState() {
    super.initState();
    final inv = widget.invite;
    if (inv != null) {
      try {
        final (u, c) = parsePair('', inv);
        server.text = shortServer(u);
        code.text = c;
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    server.dispose();
    code.dispose();
    recovery.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final s = AppScope.read(context);
    final nm = name.text.trim().isEmpty ? _defaultName() : name.text.trim();
    setState(() {
      busy = true;
      error = '';
      check = '';
    });
    try {
      if (widget.recover) {
        final url = normalizeUrl(server.text);
        if (url.isEmpty) throw SyncError('Enter your sync server.');
        final st = await widget.restore(url, recovery.text, nm, main: makeMain);
        await _done(s, st);
        return;
      }
      final (url, c) = parsePair(server.text, code.text);
      final j = await joinSync(url, c, nm);
      if (cancelled) return;
      setState(() => check = j.check);
      final started = DateTime.now();
      while (!cancelled) {
        await Future.delayed(const Duration(milliseconds: 1500));
        if (cancelled) return;
        if (DateTime.now().difference(started) > const Duration(minutes: 10)) throw SyncError('Nobody approved this phone in time.');
        final st = await pollJoin(j, nm);
        if (st != null) {
          await _done(s, st);
          return;
        }
      }
    } catch (e) {
      if (!cancelled) {
        setState(() {
          error = '$e';
          busy = false;
          check = '';
        });
      }
    }
  }

  Future<void> _done(AppState s, SyncState st) async {
    if (cancelled) return;
    await s.turnSyncOn(st);
    if (!mounted || cancelled) return;
    Navigator.of(context).popUntil((r) => r.settings.name == 'sync' || r.isFirst);
    toast(context, 'Sync is on. Your servers are on their way.');
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final rec = widget.recover;
    return Scaffold(
      appBar: AppBar(title: Text(rec ? 'Use the recovery key' : 'Join sync')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 32), children: [
        if (check.isNotEmpty) ...[
          Text('Check the numbers', style: TextStyle(fontFamily: 'SpaceGrotesk', fontSize: 20, fontWeight: FontWeight.w600, color: p.text)),
          const SizedBox(height: 6),
          Text('Your computer shows the same six digits. Approve this phone there.', style: TextStyle(color: p.dim, height: 1.4)),
          const SizedBox(height: 20),
          Center(child: Text(check, style: TextStyle(fontFamily: 'CascadiaMono', fontSize: 40, letterSpacing: 4, color: p.accent, fontWeight: FontWeight.w600))),
          const SizedBox(height: 20),
          const Center(child: CircularProgressIndicator()),
          const SizedBox(height: 12),
          Center(child: Text('Waiting for approval…', style: TextStyle(color: p.dim))),
          const SizedBox(height: 20),
          OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ] else ...[
          Text(
            rec
                ? 'Enter your sync server and the recovery key you saved when sync was set up.'
                : 'On your main device, open Sync → Add a device. It shows the server and an 8-character code.',
            style: TextStyle(color: p.dim, height: 1.4),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: server,
            autocorrect: false,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'Sync server', hintText: 'your-account, or a full address'),
          ),
          const SizedBox(height: 14),
          if (rec)
            TextField(
              controller: recovery,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              maxLines: 2,
              minLines: 1,
              style: const TextStyle(fontFamily: 'CascadiaMono'),
              decoration: const InputDecoration(labelText: 'Recovery key', hintText: 'XXXX-XXXX-XXXX-…'),
            )
          else
            TextField(
              controller: code,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              style: const TextStyle(fontFamily: 'CascadiaMono', fontSize: 18, letterSpacing: 2),
              decoration: const InputDecoration(labelText: 'Pairing code', hintText: 'K7P4-QX9M'),
            ),
          if (rec)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: makeMain,
              onChanged: busy ? null : (v) => setState(() => makeMain = v),
              title: const Text('Make this phone the main device'),
              subtitle: Text('The main device adds and removes devices and makes new recovery keys. Turn this on when the old main device is lost.', style: TextStyle(color: p.dim, fontSize: 12.5)),
            ),
          const SizedBox(height: 14),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Name of this phone', helperText: 'How it appears in the device list')),
          if (error.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(error, style: TextStyle(color: p.red)),
          ],
          const SizedBox(height: 22),
          FilledButton(
            onPressed: busy ? null : _go,
            child: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(rec ? 'Restore' : 'Join'),
          ),
        ],
      ]),
    );
  }
}

// --- letting another device in ---------------------------------------------------------------

class AddDevicePage extends StatefulWidget {
  const AddDevicePage({super.key});

  @override
  State<AddDevicePage> createState() => _AddDevicePageState();
}

class _AddDevicePageState extends State<AddDevicePage> {
  Inviting? inv;
  String error = '';
  (String, String)? joined; // name, pub
  bool approving = false;
  String done = '';
  bool closed = false;
  Worker? w;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    closed = true;
    final i = inv;
    if (i != null && done.isEmpty && w != null) denyPair(w!, i.code);
    super.dispose();
  }

  Future<void> _start() async {
    final s = AppScope.read(context);
    final st = s.sync;
    if (st == null) return;
    w = st.worker;
    try {
      final i = await startPair(w!);
      if (!mounted) return;
      setState(() => inv = i);
      final started = DateTime.now();
      while (!closed && joined == null) {
        await Future.delayed(const Duration(milliseconds: 1500));
        if (closed) return;
        if (DateTime.now().difference(started) > const Duration(minutes: 10)) throw SyncError('The pairing code expired. Start again.');
        final r = await pairStatus(w!, i.code);
        if (r != null && mounted) setState(() => joined = r);
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> _approve() async {
    final s = AppScope.read(context);
    final (name, pub) = joined!;
    setState(() => approving = true);
    try {
      await approvePair(w!, inv!, pub, s.sync!.key);
      if (!mounted) return;
      setState(() => done = name);
      await s.loadDevices();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => approving = false);
    }
  }

  Future<void> _deny() async {
    final i = inv;
    if (i != null && w != null) await denyPair(w!, i.code);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final s = AppScope.of(context);
    final i = inv;
    final j = joined;
    Widget body;
    if (error.isNotEmpty) {
      body = EmptyState(icon: Icons.error_outline_rounded, title: 'Could not add the device', body: error);
    } else if (done.isNotEmpty) {
      body = EmptyState(
        icon: Icons.check_circle_rounded,
        title: '$done is in',
        body: 'It syncs from now on.',
        action: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
      );
    } else if (i == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (j != null) {
      final check = SyncCrypto.checkCode(i.myPub, j.$2);
      body = ListView(padding: const EdgeInsets.all(24), children: [
        Text('${j.$1} wants to join', style: TextStyle(fontFamily: 'SpaceGrotesk', fontSize: 20, fontWeight: FontWeight.w600, color: p.text)),
        const SizedBox(height: 6),
        Text('Approve only if it shows the same six digits.', style: TextStyle(color: p.dim)),
        const SizedBox(height: 24),
        Center(child: Text(check, style: TextStyle(fontFamily: 'CascadiaMono', fontSize: 40, letterSpacing: 4, color: p.accent, fontWeight: FontWeight.w600))),
        const SizedBox(height: 28),
        FilledButton(onPressed: approving ? null : _approve, child: Text(approving ? 'Approving…' : 'The numbers match, approve')),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: approving ? null : _deny, child: const Text('Deny')),
      ]);
    } else {
      final url = s.sync?.url ?? '';
      body = ListView(padding: const EdgeInsets.all(24), children: [
        Text('On the other device, choose Join sync and scan this code.', style: TextStyle(color: p.dim, height: 1.4)),
        const SizedBox(height: 20),
        Center(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: QrImageView(data: pairInvite(url, i.code), size: 220, backgroundColor: Colors.white),
          ),
        ),
        const SizedBox(height: 22),
        Text('Or type these', style: TextStyle(color: p.faint, fontSize: 12, letterSpacing: 0.6)),
        const SizedBox(height: 8),
        Tile(
          margin: EdgeInsets.zero,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Server', style: TextStyle(color: p.dim, fontSize: 12)),
            SelectableText(shortServer(url), style: const TextStyle(fontFamily: 'CascadiaMono', fontSize: 15)),
            const SizedBox(height: 10),
            Text('Pairing code', style: TextStyle(color: p.dim, fontSize: 12)),
            SelectableText(i.code, style: TextStyle(fontFamily: 'CascadiaMono', fontSize: 24, letterSpacing: 3, color: p.accent)),
          ]),
        ),
        const SizedBox(height: 20),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 10),
          Text('Waiting for the other device…', style: TextStyle(color: p.dim)),
        ]),
      ]);
    }
    return Scaffold(appBar: AppBar(title: const Text('Add a device')), body: body);
  }
}

/// The server keeps only a device's name, so its kind is guessed from that.
IconData deviceIcon(String name) {
  final n = name.toLowerCase();
  if (RegExp(r'ipad|tablet|\btab\b').hasMatch(n)) return Icons.tablet_android_rounded;
  if (RegExp(r'phone|android|pixel|galaxy|samsung|\bs\d{2}\b|xiaomi|redmi|poco|oppo|vivo|realme|oneplus|huawei|honor|nokia|moto|xperia|nothing|emulator').hasMatch(n)) {
    return Icons.smartphone_rounded;
  }
  if (RegExp(r'\bpc\b|-pc|desktop|laptop|macbook|\bmac\b|imac|windows|linux|ubuntu|workstation|thinkpad').hasMatch(n)) return Icons.computer_rounded;
  return Icons.devices_rounded;
}
