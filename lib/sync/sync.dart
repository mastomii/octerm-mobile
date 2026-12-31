import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';


import '../model.dart';
import 'crypto.dart';
import 'mlkem.dart';

part 'rotation.dart';

/// A port of the desktop's src/sync (api.rs, mod.rs, pair.rs). The server is the same Cloudflare
/// Worker; it stores one sealed row per item and never sees anything in the clear.

const workerName = 'octerm-sync';
const syncKinds = ['host', 'group', 'key', 'known', 'snippet', 'forward'];

class SyncUnauthorized implements Exception {
  final String message;
  SyncUnauthorized(this.message);
  @override
  String toString() => message;
}

class SyncError implements Exception {
  final String message;

  /// The HTTP status when the server answered with an error; 0 otherwise.
  final int status;
  SyncError(this.message, {this.status = 0});
  @override
  String toString() => message;
}

String normalizeUrl(String input) {
  var s = input.trim();
  while (s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  if (s.isEmpty) return '';
  if (s.contains('://')) return s;
  if (s.contains('.') || s.contains(':')) {
    final local = s.startsWith('localhost') || s.startsWith('127.');
    return '${local ? 'http' : 'https'}://$s';
  }
  return 'https://$workerName.$s.workers.dev';
}

String shortServer(String url) {
  var host = url.replaceFirst('https://', '').replaceFirst('http://', '');
  while (host.endsWith('/')) {
    host = host.substring(0, host.length - 1);
  }
  const prefix = '$workerName.';
  if (host.startsWith(prefix) && host.endsWith('.workers.dev')) {
    final rest = host.substring(prefix.length, host.length - '.workers.dev'.length);
    if (!rest.contains('.')) return rest;
  }
  return host;
}

// --- HTTP -------------------------------------------------------------------------------------

class Worker {
  final String base;
  final String token;
  final int epoch;
  Worker(String base, this.token, {this.epoch = 1}) : base = normalizeUrl(base);

  static final _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..userAgent = 'Octerm-Mobile/1.0';

  Future<dynamic> _send(String method, String path, [Object? body]) async {
    final HttpClientResponse resp;
    String text;
    try {
      final req = await _http.openUrl(method, Uri.parse('$base$path'));
      if (token.isNotEmpty) req.headers.set('authorization', 'Bearer $token');
      req.headers.set('x-octerm-epoch', epoch.toString());
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      resp = await req.close().timeout(const Duration(seconds: 40));
      text = await resp.transform(utf8.decoder).join().timeout(const Duration(seconds: 40));
    } on TimeoutException {
      throw SyncError('The server did not answer in time.');
    } on SocketException catch (e) {
      if (e.osError?.message.toLowerCase().contains('host') == true || e.message.contains('lookup')) {
        throw SyncError("The server's name could not be found (no internet, or the address is wrong).");
      }
      throw SyncError('Could not connect to the server.');
    } on HandshakeException {
      throw SyncError('Could not make a secure connection to the server.');
    } on FormatException {
      throw SyncError('That is not a valid server address.');
    }
    dynamic v;
    try {
      v = jsonDecode(text);
    } catch (_) {
      v = text.length > 300 ? text.substring(0, 300) : text;
    }
    final status = resp.statusCode;
    if (status >= 200 && status < 300) return v;
    final msg = v is Map && v['error'] is String ? v['error'] as String : (v is String ? v : jsonEncode(v));
    if (status == 401) throw SyncUnauthorized(msg);
    // The worker's own refusals are written for people; anything else keeps the status for context.
    throw SyncError(v is Map && v['error'] is String && status < 500 ? msg : '$msg (HTTP $status)', status: status);
  }

  Future<dynamic> get(String path) => _send('GET', path);
  Future<dynamic> post(String path, Object body) => _send('POST', path, body);
  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<void> ping() async => version();

  /// The protocol version the server runs (`VERSION` in the worker; 1 before it was reported).
  Future<int> version() async {
    final v = await get('/v1/ping');
    if (v is! Map || v['app'] != 'octerm-sync') throw SyncError('That address is not an Octerm sync server.');
    return (v['version'] as num?)?.toInt() ?? 1;
  }
}

// --- state ------------------------------------------------------------------------------------

class SyncState {
  String url;
  String deviceId;
  String deviceName;
  String token;
  Uint8List key;
  int epoch = 1;
  Uint8List? recipientSeed;
  int cursor;
  Map<String, String> hashes;
  int lastOk;

  /// When the device token was issued (ms). It is replaced after [tokenDays], like the desktop.
  int tokenAt;
  static const tokenDays = 30;

  SyncState({required this.url, required this.deviceId, required this.deviceName, required this.token, required this.key, this.cursor = 0, Map<String, String>? hashes, this.lastOk = 0, int? tokenAt})
      : hashes = hashes ?? {},
        tokenAt = tokenAt ?? DateTime.now().millisecondsSinceEpoch;

  bool tokenDue(int nowMs) => nowMs - tokenAt > tokenDays * 86400000;

  Worker get worker => Worker(url, token, epoch: epoch);

  Map<String, dynamic> toJson() => {
        'url': url,
        'device_id': deviceId,
        'device_name': deviceName,
        'token': token,
        'key': base64Encode(key),
        'epoch': epoch,
        if (recipientSeed != null) 'recipient_seed': base64Encode(recipientSeed!),
        'cursor': cursor,
        'hashes': hashes,
        'last_ok': lastOk,
        'token_at': tokenAt,
      };

  static SyncState? fromJson(Map<String, dynamic>? j) {
    if (j == null || j['url'] is! String || j['key'] is! String) return null;
    return SyncState(
      url: j['url'] as String,
      deviceId: (j['device_id'] ?? '') as String,
      deviceName: (j['device_name'] ?? '') as String,
      token: (j['token'] ?? '') as String,
      key: base64Decode(j['key'] as String),
      cursor: (j['cursor'] as num?)?.toInt() ?? 0,
      hashes: {for (final e in ((j['hashes'] as Map?) ?? {}).entries) '${e.key}': '${e.value}'},
      lastOk: (j['last_ok'] as num?)?.toInt() ?? 0,
      // A state saved before rotation existed counts as old, so its token is replaced soon.
      tokenAt: (j['token_at'] as num?)?.toInt() ?? 0,
    )
      ..epoch = j['epoch'] as int? ?? 1
      ..recipientSeed = j['recipient_seed'] == null ? null : base64Decode(j['recipient_seed'] as String);
  }
}

// --- items ------------------------------------------------------------------------------------

class SyncItem {
  final String kind;
  final String id;
  final String json;
  final String hash;
  SyncItem(this.kind, this.id, this.json) : hash = SyncCrypto.itemHash(json);
  String get key => '$kind/$id';
}

List<SyncItem> syncItems(Db db) => [
      for (final x in db.hosts) SyncItem('host', x.id, jsonEncode(x.toJson())),
      for (final x in db.groups) SyncItem('group', x.id, jsonEncode(x.toJson())),
      for (final x in db.keys) SyncItem('key', x.id, jsonEncode(x.toJson())),
      for (final x in db.knownHosts) SyncItem('known', x.id, jsonEncode(x.toJson())),
      for (final x in db.snippets) SyncItem('snippet', x.id, jsonEncode(x.toJson())),
      for (final x in db.portForwards) SyncItem('forward', x.id, jsonEncode(x.toJson()..['status'] = '')),
    ];

class SyncChange {
  final String kind, id;
  final Object? item; // null = delete
  final String? expect; // the local hash this change was computed against
  SyncChange(this.kind, this.id, String? json, this.expect) : item = json == null ? null : _decode(kind, id, json);

  // Reject a bad pull before applying any rows or recording a hash for a missing item.
  static Object _decode(String kind, String id, String json) {
    try {
      final m = jsonDecode(json) as Map<String, dynamic>;
      if (m['id'] != id || id.isEmpty) throw const FormatException();
      return switch (kind) {
        'host' => Host.fromJson(m),
        'group' => Group.fromJson(m),
        'key' => SshKey.fromJson(m),
        'known' => KnownHost.fromJson(m),
        'snippet' => Snippet.fromJson(m),
        'forward' => PortForward.fromJson(m),
        _ => throw const FormatException(),
      };
    } catch (_) {
      throw SyncError('An item on the server has invalid data.');
    }
  }
}

String? _currentHash(Db db, String kind, String id) {
  for (final i in syncItems(db)) {
    if (i.kind == kind && i.id == id) return i.hash;
  }
  return null;
}

void _upsert<T>(List<T> list, String id, T v, String Function(T) idOf) {
  final i = list.indexWhere((x) => idOf(x) == id);
  i >= 0 ? list[i] = v : list.add(v);
}

/// Applies pulled changes, skipping any whose item changed here meanwhile. Returns how many applied.
int applyChanges(Db db, List<SyncChange> changes) {
  var n = 0;
  for (final c in changes) {
    if (_currentHash(db, c.kind, c.id) != c.expect) continue;
    final item = c.item;
    if (item == null) {
      switch (c.kind) {
        case 'host':
          db.hosts.removeWhere((x) => x.id == c.id);
        case 'group':
          db.groups.removeWhere((x) => x.id == c.id);
        case 'key':
          db.keys.removeWhere((x) => x.id == c.id);
        case 'known':
          db.knownHosts.removeWhere((x) => x.id == c.id);
        case 'snippet':
          db.snippets.removeWhere((x) => x.id == c.id);
        case 'forward':
          db.portForwards.removeWhere((x) => x.id == c.id);
        default:
          continue;
      }
      n++;
      continue;
    }
    switch (item) {
      case Host h:
        _upsert(db.hosts, c.id, h, (x) => x.id);
      case Group g:
        _upsert(db.groups, c.id, g, (x) => x.id);
      case SshKey k:
        _upsert(db.keys, c.id, k, (x) => x.id);
      case KnownHost k:
        _upsert(db.knownHosts, c.id, k, (x) => x.id);
      case Snippet s:
        _upsert(db.snippets, c.id, s, (x) => x.id);
      case PortForward p:
        final old = db.portForwards.where((p) => p.id == c.id).firstOrNull?.status;
        if (old != null) p.status = old;
        _upsert(db.portForwards, c.id, p, (x) => x.id);
    }
    n++;
  }
  return n;
}

class CycleOut {
  final List<SyncChange> changes;
  final int cursor;
  final Map<String, String> hashes;
  final int pulled, pushed;
  CycleOut(this.changes, this.cursor, this.hashes, this.pulled, this.pushed);
}

/// One sync round: pull everything since [cursor], decide per item, push what changed here.
/// Same rules as the desktop: an item changed on both sides keeps this device's version.
Future<CycleOut> syncCycle(Worker w, List<int> key, List<SyncItem> local, int cursor, Map<String, String> hashes0) async {
  final hashes = Map<String, String>.of(hashes0);
  final view = <String, String?>{for (final i in local) i.key: i.hash};
  final byKey = {for (final i in local) i.key: i};
  final changes = <SyncChange>[];
  var pulled = 0;

  while (true) {
    final v = await w.get('/v1/items?since=$cursor') as Map;
    for (final r in (v['items'] as List? ?? const [])) {
      final kind = '${r['kind'] ?? ''}', id = '${r['id'] ?? ''}';
      if (!syncKinds.contains(kind)) continue;
      if (id.isEmpty || r['id'] is! String) throw SyncError('An item on the server has an invalid ID.');
      final k = '$kind/$id';
      final lhash = view[k];
      final snap = hashes[k];
      final changedHere = lhash != snap;
      if (r['deleted'] == true) {
        if (lhash == null) {
          hashes.remove(k);
        } else if (!changedHere) {
          changes.add(SyncChange(kind, id, null, lhash));
          view[k] = null;
          hashes.remove(k);
          pulled++;
        }
        continue;
      }
      final Uint8List plain;
      try {
        plain = await SyncCrypto.open(key, k, '${r['blob'] ?? ''}');
      } catch (_) {
        throw SyncError('An item on the server could not be decrypted: this device has a different vault key.');
      }
      final String json;
      try {
        json = utf8.decode(plain);
      } on FormatException {
        throw SyncError('An item on the server has invalid data.');
      }
      final rhash = SyncCrypto.itemHash(json);
      if (lhash == rhash) {
        hashes[k] = rhash;
      } else if (!changedHere) {
        changes.add(SyncChange(kind, id, json, lhash));
        view[k] = rhash;
        hashes[k] = rhash;
        pulled++;
      }
    }
    cursor = (v['rev'] as num?)?.toInt() ?? cursor;
    if (v['more'] != true) break;
  }

  final out = <(Map<String, Object>, String, String?)>[];
  final keys = {...view.keys, ...hashes.keys};
  for (final k in keys) {
    final cur = view[k];
    final snap = hashes[k];
    if (cur == snap) continue;
    final slash = k.indexOf('/');
    final kind = k.substring(0, slash), id = k.substring(slash + 1);
    final it = byKey[k];
    if (cur != null && it != null && it.hash == cur) {
      out.add(({'kind': kind, 'id': id, 'deleted': false, 'blob': await SyncCrypto.seal(key, k, utf8.encode(it.json))}, k, cur));
    } else if (cur == null && snap != null) {
      out.add(({'kind': kind, 'id': id, 'deleted': true, 'blob': ''}, k, null));
    }
  }
  for (var i = 0; i < out.length; i += 200) {
    final chunk = out.sublist(i, i + 200 > out.length ? out.length : i + 200);
    await w.post('/v1/items', {'items': [for (final c in chunk) c.$1]});
    for (final (_, k, h) in chunk) {
      h == null ? hashes.remove(k) : hashes[k] = h;
    }
  }
  return CycleOut(changes, cursor, hashes, pulled, out.length);
}

// --- recovery ---------------------------------------------------------------------------------

Future<Uint8List> renewRecovery(Worker w, List<int> key) async {
  final secret = SyncCrypto.random(20);
  final (auth, wrap) = await SyncCrypto.recoveryParts(secret);
  await w.post('/v1/recovery', {'auth': auth, 'wrapped': await SyncCrypto.seal(wrap, 'recovery', key)});
  return secret;
}

Uint8List _recoverySecret(String recovery) {
  try {
    return SyncCrypto.recoveryParse(recovery);
  } on FormatException catch (e) {
    throw SyncError(e.message);
  }
}

/// Sign in a new device with the recovery key, and make it the main device if [main].
Future<SyncState> recoverSync(String url, String recovery, String name, {bool main = false}) async {
  final secret = _recoverySecret(recovery);
  final w = Worker(url, '');
  await w.ping();
  final (auth, wrap) = await SyncCrypto.recoveryParts(secret);
  final v = await w.post('/v1/recover', {'auth': auth, 'name': name, 'master': main}) as Map;
  final Uint8List key;
  try {
    key = await SyncCrypto.open(wrap, 'recovery', '${v['wrapped'] ?? ''}');
  } catch (_) {
    throw SyncError('That recovery key does not open this sync.');
  }
  if (key.length != 32) throw SyncError('a key must be 32 bytes');
  return SyncState(url: w.base, deviceId: '${v['device_id'] ?? ''}', deviceName: name, token: '${v['token'] ?? ''}', key: key);
}

// --- devices ----------------------------------------------------------------------------------

/// Make device [to] the main device: the one that removes devices and renews the recovery key.
/// The recovery key proves it is the owner asking.
Future<void> makeMain(Worker w, String recovery, String to) async {
  final (auth, _) = await SyncCrypto.recoveryParts(_recoverySecret(recovery));
  await w.post('/v1/master', {'auth': auth, 'to': to});
}

/// Ask for a new device token. The old one keeps working until the new one is first used, so save
/// the new one before using it. Null when the server is too old to rotate tokens.
Future<String?> rotateToken(Worker w) async {
  try {
    final v = await w.post('/v1/token', {});
    final t = v is Map ? v['token'] : null;
    return t is String && t.isNotEmpty ? t : null;
  } on SyncError catch (e) {
    if (e.status == 404) return null;
    rethrow;
  }
}

class SyncDevice {
  final String id, name;
  final int created, seen;

  /// The main device: it removes devices and renews the recovery key, and no other device can
  /// remove it.
  final bool main;
  SyncDevice(this.id, this.name, this.created, this.seen, {this.main = false});
}

Future<List<SyncDevice>> listDevices(Worker w) async {
  final v = await w.get('/v1/devices') as Map;
  final main = '${v['master'] ?? ''}';
  return [
    for (final d in (v['devices'] as List? ?? const []))
      SyncDevice('${d['id'] ?? ''}', '${d['name'] ?? ''}', (d['created'] as num?)?.toInt() ?? 0, (d['seen'] as num?)?.toInt() ?? 0,
          main: main.isNotEmpty && '${d['id']}' == main),
  ];
}

Future<void> revokeDevice(Worker w, String id) => w.delete('/v1/devices/${Uri.encodeComponent(id)}');

// --- pairing ----------------------------------------------------------------------------------

String _enc(String s) => utf8.encode(s).map((b) {
      final c = String.fromCharCode(b);
      return RegExp(r'[A-Za-z0-9\-._~]').hasMatch(c) ? c : '%${b.toRadixString(16).toUpperCase().padLeft(2, '0')}';
    }).join();

String pairInvite(String url, String code) => 'octerm://pair?u=${_enc(url)}&c=$code';

String normCode(String c) {
  final s = c.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
  if (s.length != 8) throw SyncError('The pairing code has 8 characters, like K7P4-QX9M.');
  return '${s.substring(0, 4)}-${s.substring(4)}';
}

/// (server url, code) from what was typed or scanned.
(String, String) parsePair(String server, String code) {
  for (final s in [code.trim(), server.trim()]) {
    if (s.startsWith('octerm://pair?')) {
      String u = '', c = '';
      for (final kv in s.substring('octerm://pair?'.length).split('&')) {
        final i = kv.indexOf('=');
        if (i < 0) continue;
        final v = Uri.decodeComponent(kv.substring(i + 1));
        if (kv.startsWith('u=')) u = v;
        if (kv.startsWith('c=')) c = v;
      }
      if (u.isNotEmpty && c.isNotEmpty) return (normalizeUrl(u), normCode(c));
    }
  }
  if (server.trim().isEmpty) throw SyncError('Enter the sync server shown on your other device.');
  return (normalizeUrl(server), normCode(code));
}

/// This device asking to join; [check] must match the code on the approving device.
class Joining {
  final Worker worker;
  final String code;
  final PairEphemeral mine;
  final String ownerPub;
  final String check;
  Joining(this.worker, this.code, this.mine, this.ownerPub, this.check);
  String get myPub => mine.public;
}

Future<Joining> joinSync(String url, String code, String name) async {
  final w = Worker(url, '');
  await w.ping();
  // The owner's keys first: the post-quantum secret is encapsulated to them before joining.
  final Map hello;
  try {
    hello = await w.post('/v1/pair/hello', {'code': code}) as Map;
  } on SyncError catch (e) {
    if (e.status == 404 && !e.message.contains('code')) {
      throw SyncError('The sync server is too old for this version of Octerm. Update it from the main device (Settings → Sync → Update sync server).');
    }
    rethrow;
  }
  final owner = '${hello['owner_pub'] ?? ''}';
  final mine = await SyncCrypto.ephemeralFor(owner);
  final v = await w.post('/v1/pair/join', {'code': code, 'pub': mine.public, 'name': name}) as Map;
  if ('${v['owner_pub'] ?? ''}' != owner) throw SyncError('The pairing code changed while joining. Ask for a new code.');
  return Joining(w, code, mine, owner, SyncCrypto.checkCode(owner, mine.public));
}

/// Null while the other device has not approved yet.
Future<SyncState?> pollJoin(Joining j, String name) async {
  final v = await j.worker.post('/v1/pair/result', {'code': j.code, 'pub': j.myPub}) as Map;
  switch (v['state']) {
    case 'waiting':
      return null;
    case 'done':
      final k = await SyncCrypto.pairKey(j.mine, j.ownerPub, j.ownerPub, j.myPub);
      final key = await SyncCrypto.open(k, 'pair', '${v['sealed'] ?? ''}');
      if (key.length != 32) throw SyncError('a key must be 32 bytes');
      return SyncState(url: j.worker.base, deviceId: '${v['device_id'] ?? ''}', deviceName: name, token: '${v['token'] ?? ''}', key: key);
    default:
      throw SyncError('The other device declined, or the code expired.');
  }
}

/// This device letting another one in.
class Inviting {
  final String code;
  final PairEphemeral mine;
  Inviting(this.code, this.mine);
  String get myPub => mine.public;
}

Future<Inviting> startPair(Worker w) async {
  final mine = await SyncCrypto.ephemeral();
  final v = await w.post('/v1/pair/start', {'pub': mine.public}) as Map;
  return Inviting('${v['code'] ?? ''}', mine);
}

/// waiting → null; joined → (name, pub); gone → throws.
Future<(String, String)?> pairStatus(Worker w, String code) async {
  final v = await w.get('/v1/pair/status?code=$code') as Map;
  switch (v['state']) {
    case 'waiting':
      return null;
    case 'joined':
      return ('${v['name'] ?? 'A device'}', '${v['pub'] ?? ''}');
    default:
      throw SyncError('The pairing code expired.');
  }
}

Future<void> approvePair(Worker w, Inviting inv, String joinerPub, List<int> key) async {
  final k = await SyncCrypto.pairKey(inv.mine, joinerPub, inv.myPub, joinerPub);
  await w.post('/v1/pair/approve', {'code': inv.code, 'pub': joinerPub, 'sealed': await SyncCrypto.seal(k, 'pair', key)});
}

Future<void> denyPair(Worker w, String code) async {
  try {
    await w.post('/v1/pair/deny', {'code': code});
  } catch (_) {}
}
