import 'dart:async';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';

import 'background.dart';
import 'local/local_shell.dart';
import 'model.dart';
import 'ssh/session.dart';
import 'store.dart';
import 'sync/sync.dart';

/// The app's single source of truth: the data file and the open sessions.
class AppState extends ChangeNotifier with WidgetsBindingObserver {
  final Store _store = Store();
  Db db = Db();
  bool loaded = false;
  bool loadFailed = false;
  bool _loading = false;
  final List<TermSession> sessions = [];
  late SessionUi ui;

  Future<void> load() async {
    if (loaded || _loading) return;
    _loading = true;
    if (loadFailed) {
      loadFailed = false;
      notifyListeners();
    }
    try {
      final local = await _store.open();
      final checkpoint = SyncState.fromJson(await _store.readSync());
      // An empty replacement would tell the server to delete every previously synced item.
      if (local == null && checkpoint != null && checkpoint.hashes.isNotEmpty) {
        throw StateError('Missing local database');
      }
      db = local ?? Db();
      sync = checkpoint;
    } catch (_) {
      loadFailed = true;
      notifyListeners();
      return;
    } finally {
      _loading = false;
    }
    loaded = true;
    notifyListeners();
    WidgetsBinding.instance.addObserver(this);
    _syncTimer = Timer.periodic(const Duration(seconds: 1), (_) => _syncTick());
    _pokeSync(0);
  }

  /// Call after changing `db`.
  void changed() {
    notifyListeners();
    unawaited(_store.save(db).catchError((_) {
      onNotice?.call('Could not save changes on this phone.');
    }));
    _afterSave();
  }

  // --- cloud sync (the desktop's protocol, same server) -----------------------------------------

  static const syncEvery = Duration(seconds: 60);
  static const syncAfterChange = Duration(seconds: 2);

  SyncState? sync;
  bool syncBusy = false;
  String syncError = '';
  (int, int) syncLast = (0, 0); // pulled, pushed
  List<SyncDevice> syncDevices = [];
  bool syncDevicesLoaded = false;
  bool syncDevicesFailed = false;
  int _deviceRequest = 0;

  /// The protocol version the sync server runs; 0 until known. Below [syncWantVersion] it lacks
  /// the main device, token rotation, main-device-only pairing or the post-quantum pairing
  /// handshake (`/v1/pair/hello`), and needs updating from Octerm on the computer.
  int syncServerVersion = 0;
  static const syncWantVersion = 6;
  DateTime _syncNext = DateTime.now();
  Timer? _syncTimer;

  /// Shown as a snackbar by the app shell (e.g. "This phone was removed from sync").
  void Function(String text)? onNotice;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _pokeSync(500);
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _pokeSync(int ms) {
    final at = DateTime.now().add(Duration(milliseconds: ms));
    if (at.isBefore(_syncNext)) _syncNext = at;
  }

  void _afterSave() {
    final st = sync;
    if (st == null) return;
    final local = syncItems(db);
    final dirty = local.length != st.hashes.length || local.any((i) => st.hashes[i.key] != i.hash);
    if (dirty) _pokeSync(syncAfterChange.inMilliseconds);
  }

  void _syncTick() {
    if (sync == null || syncBusy || DateTime.now().isBefore(_syncNext)) return;
    unawaited(syncNow());
  }

  Future<void> updateVault(String recovery, String? target) async {
    final st = sync;
    if (st == null || syncBusy) throw SyncError('Wait for sync to finish.');
    syncBusy = true;
    notifyListeners();
    try {
      if (target == null) {
        await st.unlockVault(recovery);
      } else {
        await st.rotateVault(recovery, target);
      }
      if (sync != st) return;
      await _store.writeSync(st.toJson());
      syncError = '';
    } finally {
      syncBusy = false;
      _pokeSync(0);
      notifyListeners();
    }
  }

  Future<void> syncNow() async {
    final st = sync;
    if (st == null || syncBusy) return;
    syncBusy = true;
    _syncNext = DateTime.now().add(syncEvery);
    notifyListeners();
    try {
      await st.refreshVault(() async {
        if (sync != st) throw SyncError('Sync was turned off.');
        await _store.writeSync(st.toJson());
      });
      if (sync != st) return;
      final out = await syncCycle(st.worker, st.key, syncItems(db), st.cursor, st.hashes);
      if (sync != st) return; // turned off meanwhile
      final n = applyChanges(db, out.changes);
      // A retry may already have the pulled items in memory after a failed save.
      if (n > 0 || !mapEquals(st.hashes, out.hashes)) {
        await _store.save(db);
        if (sync != st) return;
      }
      final lastOk = nowMs();
      await _store.writeSync(st.toJson()
        ..['cursor'] = out.cursor
        ..['hashes'] = out.hashes
        ..['last_ok'] = lastOk);
      if (sync != st) return;
      st.cursor = out.cursor;
      st.hashes = out.hashes;
      st.lastOk = lastOk;
      syncLast = (out.pulled, out.pushed);
      syncError = '';
      await _rotateTokenIfDue(st);
    } on SyncUnauthorized {
      if (sync != st) return;
      await _signedOut('This phone was removed from sync. Your data here is kept.');
    } catch (e) {
      if (sync != st) return;
      syncError = '$e';
      _syncNext = DateTime.now().add(const Duration(seconds: 30));
    } finally {
      syncBusy = false;
      notifyListeners();
    }
  }

  /// Replace the device token now and then, like the desktop. The new token is used only once it
  /// is saved; until then the old one keeps working, so a failure here changes nothing.
  Future<void> _rotateTokenIfDue(SyncState st) async {
    if (!st.tokenDue(nowMs())) return;
    try {
      final t = await rotateToken(st.worker);
      if (sync != st) return;
      if (t == null) {
        st.tokenAt = nowMs(); // an older server: ask again in a month
      } else {
        final (oldToken, oldAt) = (st.token, st.tokenAt);
        st.token = t;
        st.tokenAt = nowMs();
        try {
          await _store.writeSync(st.toJson());
        } catch (_) {
          st.token = oldToken;
          st.tokenAt = oldAt;
          rethrow;
        }
        return;
      }
      await _store.writeSync(st.toJson());
    } on SyncUnauthorized {
      rethrow;
    } catch (_) {
      // Try again on a later cycle.
    }
  }

  Future<void> _signedOut(String why) async {
    sync = null;
    syncDevices = [];
    syncDevicesLoaded = false;
    syncError = '';
    await _store.writeSync(null);
    onNotice?.call(why);
  }

  Future<void> turnSyncOn(SyncState st) async {
    sync = st;
    syncError = '';
    syncDevicesLoaded = false;
    try {
      await _store.writeSync(st.toJson());
    } catch (_) {
      if (sync == st) sync = null;
      rethrow;
    }
    if (sync != st) return;
    _syncNext = DateTime.now();
    notifyListeners();
    unawaited(loadDevices());
  }

  /// Stops syncing on this phone; the data here stays. Tells the server to forget this device.
  Future<void> turnSyncOff() async {
    final st = sync;
    if (st == null) return;
    try {
      await revokeDevice(st.worker, st.deviceId);
    } on SyncUnauthorized {
      // Already removed on the server.
    }
    if (sync != st) return;
    sync = null;
    syncDevices = [];
    syncDevicesLoaded = false;
    syncError = '';
    await _store.writeSync(null);
    notifyListeners();
  }

  /// Quit: closes every session (so each lands in History), saves, and ends the app.
  Future<void> quit() async {
    if (!loaded) return Background.exit();
    for (final x in [...sessions]) {
      closeSession(x);
    }
    await _store.save(db);
    await Background.exit();
  }

  /// Forgot the PIN: everything this app keeps on the phone goes (servers, keys, sync login, the
  /// local terminal's home folder). Synced data comes back by joining sync again.
  Future<void> eraseLocal() async {
    for (final x in [...sessions]) {
      x.disconnect();
    }
    sessions.clear();
    sync = null;
    syncDevices = [];
    syncDevicesLoaded = false;
    syncError = '';
    await _store.writeSync(null);
    db = Db();
    await _store.save(db);
    await LocalShell.erase();
    notifyListeners();
  }

  Future<void> loadDevices() async {
    final st = sync;
    if (st == null) return;
    final request = ++_deviceRequest;
    bool stale() => sync != st || request != _deviceRequest;
    syncDevicesLoaded = false;
    syncDevicesFailed = false;
    // Also called during SyncPage.initState.
    scheduleMicrotask(notifyListeners);
    try {
      final devices = await listDevices(st.worker);
      if (stale()) return;
      final version = await st.worker.version();
      if (stale()) return;
      syncDevices = devices;
      syncServerVersion = version;
      syncDevicesLoaded = true;
    } on SyncUnauthorized {
      if (stale()) return;
      await _signedOut('This phone was removed from sync. Your data here is kept.');
    } catch (_) {
      if (stale()) return;
      syncDevicesFailed = true;
    }
    notifyListeners();
  }

  /// The main device removes devices and renews the recovery key; no other device can remove it.
  /// Null on a server from before there was a main device.
  SyncDevice? get syncMain {
    for (final d in syncDevices) {
      if (d.main) return d;
    }
    return null;
  }

  /// True when this phone may remove other devices and renew the recovery key. On an old server
  /// without a main device every device may, as before.
  bool get syncIsMain {
    if (!syncDevicesLoaded || syncDevices.isEmpty) return false;
    final m = syncMain;
    return m == null ? syncServerVersion > 0 && syncServerVersion < 5 : m.id == sync?.deviceId;
  }

  Settings get settings => db.settings;

  ThemeMode get themeMode => switch (settings.theme) {
        'light' => ThemeMode.light,
        'system' => ThemeMode.system,
        _ => ThemeMode.dark,
      };

  // --- hosts -----------------------------------------------------------------------------------

  void saveHost(Host h) {
    h.updated = nowMs();
    final i = db.hosts.indexWhere((x) => x.id == h.id);
    if (i >= 0) {
      db.hosts[i] = h;
    } else {
      db.hosts.add(h);
    }
    changed();
  }

  void deleteHost(String id) {
    db.hosts.removeWhere((h) => h.id == id);
    for (final h in db.hosts) {
      if (h.jumpHostId == id) h.jumpHostId = null;
    }
    for (final g in db.groups) {
      if (g.jumpHostId == id) g.jumpHostId = null;
    }
    db.portForwards.removeWhere((p) => p.hostId == id);
    changed();
  }

  Host duplicateHost(Host h) {
    final c = h.copy()
      ..id = newId('host')
      ..label = '${h.displayLabel} (copy)'
      ..created = nowMs()
      ..updated = nowMs()
      ..lastConnected = 0;
    db.hosts.add(c);
    changed();
    return c;
  }

  List<Host> sortedHosts(String by) {
    final v = [...db.hosts];
    switch (by) {
      case 'recent':
        v.sort((a, b) => b.lastConnected.compareTo(a.lastConnected));
      case 'address':
        v.sort((a, b) => a.address.toLowerCase().compareTo(b.address.toLowerCase()));
      default:
        v.sort((a, b) => a.displayLabel.toLowerCase().compareTo(b.displayLabel.toLowerCase()));
    }
    return v;
  }

  List<String> get allTags => {for (final h in db.hosts) ...h.tags}.toList()..sort();

  // --- groups ----------------------------------------------------------------------------------

  void saveGroup(Group g) {
    final i = db.groups.indexWhere((x) => x.id == g.id);
    if (i >= 0) {
      db.groups[i] = g;
    } else {
      db.groups.add(g);
    }
    changed();
  }

  void deleteGroup(String id) {
    final g = db.group(id);
    for (final h in db.hosts) {
      if (h.group == id) h.group = g?.parent;
    }
    for (final x in db.groups) {
      if (x.parent == id) x.parent = g?.parent;
    }
    db.groups.removeWhere((x) => x.id == id);
    changed();
  }

  // --- keys, known hosts, snippets -----------------------------------------------------------

  void saveKey(SshKey k) {
    final i = db.keys.indexWhere((x) => x.id == k.id);
    if (i >= 0) {
      db.keys[i] = k;
    } else {
      db.keys.add(k);
    }
    changed();
  }

  void deleteKey(String id) {
    db.keys.removeWhere((k) => k.id == id);
    for (final h in db.hosts) {
      if (h.keyId == id) h.keyId = null;
    }
    for (final g in db.groups) {
      if (g.keyId == id) g.keyId = null;
    }
    changed();
  }

  void trustHostKey(KnownHost k) {
    db.knownHosts.removeWhere((x) => x.host.toLowerCase() == k.host.toLowerCase() && x.port == k.port && x.keyType == k.keyType);
    db.knownHosts.add(k);
    changed();
  }

  void deleteKnown(String id) {
    db.knownHosts.removeWhere((k) => k.id == id);
    changed();
  }

  void saveSnippet(Snippet s) {
    s.updated = nowMs();
    final i = db.snippets.indexWhere((x) => x.id == s.id);
    if (i >= 0) {
      db.snippets[i] = s;
    } else {
      db.snippets.add(s);
    }
    changed();
  }

  void deleteSnippet(String id) {
    db.snippets.removeWhere((s) => s.id == id);
    changed();
  }

  void savePortForward(PortForward p) {
    final i = db.portForwards.indexWhere((x) => x.id == p.id);
    if (i >= 0) {
      db.portForwards[i] = p;
    } else {
      db.portForwards.add(p);
    }
    changed();
  }

  void deletePortForward(String id) {
    db.portForwards.removeWhere((p) => p.id == id);
    changed();
  }

  // --- sessions --------------------------------------------------------------------------------

  Connector connector() => Connector(db, ui, trustHostKey);

  /// Opens a terminal to [h]. [then] is typed once the shell is ready.
  TermSession openSession(Host h, {String? then}) {
    final eff = db.effective(h);
    final s = TermSession(eff, connector(), onConnected: (s) => _connected(h.id, s));
    if (then != null) s.pending.add(then);
    s.addListener(notifyListeners);
    sessions.add(s);
    notifyListeners();
    unawaited(s.connect());
    return s;
  }

  Future<void> _connected(String hostId, TermSession s) async {
    final h = db.host(hostId);
    if (h == null) return;
    h.lastConnected = nowMs();
    final os = await s.detectOs();
    if (os != null) {
      s.host.os = os; // the open session's header shows it at once
      if (os != h.os) h.os = os;
    }
    changed();
  }

  /// Opens a terminal on the phone's own shell.
  TermSession openLocal({String? then}) {
    final s = TermSession.local();
    if (then != null) s.pending.add(then);
    s.addListener(notifyListeners);
    sessions.add(s);
    notifyListeners();
    unawaited(s.connect());
    return s;
  }

  void closeSession(TermSession s) {
    if (s.live || s.state == SessionState.connecting) s.disconnect();
    if (s.started > 0 && !s.local) {
      db.logs.insert(
        0,
        LogEntry(id: newId('log'), hostId: s.host.id, hostLabel: s.host.displayLabel, kind: 'ssh', started: s.started, ended: s.ended == 0 ? nowMs() : s.ended, bytes: s.bytes),
      );
      if (db.logs.length > 200) db.logs.removeRange(200, db.logs.length);
    }
    sessions.remove(s);
    s.removeListener(notifyListeners);
    s.dispose();
    changed();
  }

  int get liveSessions => sessions.where((s) => s.live).length;

  /// Files and SFTP screens with an open connection; they count toward keeping the app alive.
  int fileLinks = 0;

  void holdFiles(bool open) {
    fileLinks = (fileLinks + (open ? 1 : -1)).clamp(0, 1 << 20);
    // May be called from a widget's dispose, when the tree cannot rebuild yet.
    scheduleMicrotask(notifyListeners);
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    final terms = sessions.where((s) => s.live || s.state == SessionState.connecting).length;
    Background.update(terminals: terms, files: fileLinks);
  }

  // --- import ----------------------------------------------------------------------------------

  /// Merge an Octerm desktop backup (or another phone's export). Returns counts added/updated.
  ({int added, int updated}) importDb(Db other) {
    var added = 0, updated = 0;
    void merge<T>(List<T> mine, List<T> theirs, String Function(T) id) {
      for (final t in theirs) {
        final i = mine.indexWhere((m) => id(m) == id(t));
        if (i >= 0) {
          mine[i] = t;
          updated++;
        } else {
          mine.add(t);
          added++;
        }
      }
    }

    merge<Host>(db.hosts, other.hosts, (x) => x.id);
    merge<Group>(db.groups, other.groups, (x) => x.id);
    merge<SshKey>(db.keys, other.keys, (x) => x.id);
    merge<KnownHost>(db.knownHosts, other.knownHosts, (x) => x.id);
    merge<Snippet>(db.snippets, other.snippets, (x) => x.id);
    merge<PortForward>(db.portForwards, other.portForwards, (x) => x.id);
    changed();
    return (added: added, updated: updated);
  }
}
