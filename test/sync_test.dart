import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/model.dart';
import 'package:octerm_mobile/sync/crypto.dart';
import 'package:octerm_mobile/sync/sync.dart';

// Vectors from Node's own crypto (chacha20-poly1305, HKDF-SHA256, X25519), built the way the
// desktop's src/sync/crypto.rs does it.
const vSealed = 'CQkJCQkJCQkJCQkJh1uSs8Y0p83sSnOgXH5kTob+vJ/VNy9ctT/V';
const vAuth = 'O79rKbkyXh3g6xlH-L8nipLjpgmgHJxa43_nLz6q2mc';
const vWrap = 'Vt8G86jFalnq1MH5C5VR5MuxgiKSN2dG2y7x0XIbNDY=';
const vApub = 'pOCSkrZRwni5dyxWn1+puxPZBrRqtoyd+dwrRAn4ogk=';
const vBpub = 'zo060cy2M+x7cMF4FKXHbs0CloUFDTRHRboFhw5YfVk=';
const vCheck = '756 895';

void main() {
  test('opens items sealed elsewhere, and the row binding holds', () async {
    final key = List.filled(32, 7);
    expect(utf8.decode(await SyncCrypto.open(key, 'host/h1', vSealed)), '{"id":"h1"}');
    expect(() => SyncCrypto.open(key, 'host/h2', vSealed), throwsFormatException);
    final s = await SyncCrypto.seal(key, 'key/k', utf8.encode('x'));
    expect(utf8.decode(await SyncCrypto.open(key, 'key/k', s)), 'x');
  });

  test('recovery key: text, parse and HKDF parts', () async {
    final secret = List<int>.generate(20, (i) => i);
    final text = SyncCrypto.recoveryText(secret);
    expect(text.split('-').length, 8);
    expect(SyncCrypto.recoveryParse(text.toLowerCase().replaceAll('0', 'o')), secret);
    final (auth, wrap) = await SyncCrypto.recoveryParts(secret);
    expect(auth, vAuth);
    expect(base64Encode(wrap), vWrap);
    expect(() => SyncCrypto.recoveryParse('ABCD-EFGH'), throwsFormatException);
  });

  test('pairing: hybrid X25519 + ML-KEM-768 like the desktop', () async {
    final owner = await SyncCrypto.ephemeral();
    final op = owner.public;
    final joiner = await SyncCrypto.ephemeralFor(op);
    final jp = joiner.public;
    // X25519 public (32) + ML-KEM-768 encapsulation key (1184) / ciphertext (1088).
    expect(base64Decode(op.split('.')[0]).length, 32);
    expect(base64Decode(op.split('.')[1]).length, 1184);
    expect(base64Decode(jp.split('.')[1]).length, 1088);
    final a = await SyncCrypto.pairKey(owner, jp, op, jp);
    final b = await SyncCrypto.pairKey(joiner, op, op, jp);
    expect(a, b);
    expect(SyncCrypto.checkCode(op, jp).length, 7);
    // A swapped ML-KEM ciphertext ends with a different key.
    final other = await SyncCrypto.ephemeralFor(op);
    final forged = '${jp.split('.')[0]}.${other.public.split('.')[1]}';
    final owner2 = owner; // decapsulation is repeatable
    expect(await SyncCrypto.pairKey(owner2, forged, op, jp), isNot(b));
    // A peer without the post-quantum half is refused, with the desktop's message.
    final xOnly = op.split('.')[0];
    await expectLater(SyncCrypto.ephemeralFor(xOnly), throwsA(isA<SyncError>().having((e) => e.message, 'message', contains('post-quantum'))));
    expect(SyncCrypto.checkCode(vApub, vBpub), vCheck, reason: 'check code unchanged');
  });

  test('invites and server names parse like the desktop', () {
    const url = 'https://octerm-sync.example.workers.dev';
    final inv = pairInvite(url, 'K7P4-QX9M');
    expect(parsePair('', inv), (url, 'K7P4-QX9M'));
    expect(parsePair('example', 'k7p4qx9m'), (url, 'K7P4-QX9M'));
    expect(shortServer(url), 'example');
    expect(parsePair('127.0.0.1:8787', 'K7P4 QX9M').$1, 'http://127.0.0.1:8787');
    expect(() => parsePair('example', 'K7P4'), throwsA(isA<SyncError>()));
  });

  test('applying pulled changes respects local edits', () {
    final db = Db()..hosts.add(Host(id: 'h1', address: 'a'));
    final before = syncItems(db).single.hash;
    final remote = Host(id: 'h1', address: 'b');
    // Changed here since the pull was computed: skipped.
    expect(applyChanges(db, [SyncChange('host', 'h1', jsonEncode(remote.toJson()), 'stale')]), 0);
    expect(applyChanges(db, [SyncChange('host', 'h1', jsonEncode(remote.toJson()), before)]), 1);
    expect(db.hosts.single.address, 'b');
    expect(applyChanges(db, [SyncChange('host', 'h1', null, syncItems(db).single.hash)]), 1);
    expect(db.hosts, isEmpty);
  });

  test('device token: replaced after 30 days, and a state saved before rotation is due at once', () {
    final now = DateTime.now().millisecondsSinceEpoch;
    final st = SyncState(url: 'https://x', deviceId: 'dev-1', deviceName: 'Phone', token: 't', key: Uint8List(32));
    expect(st.tokenDue(now), isFalse);
    expect(st.tokenDue(now + 31 * 86400000), isTrue);
    final back = SyncState.fromJson(jsonDecode(jsonEncode(st.toJson())) as Map<String, dynamic>)!;
    expect(back.tokenAt, st.tokenAt);
    final legacy = st.toJson()..remove('token_at');
    expect(SyncState.fromJson(legacy)!.tokenDue(now), isTrue);
  });
}
