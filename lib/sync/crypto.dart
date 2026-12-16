import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';

import 'mlkem.dart';
import 'sync.dart' show SyncError;

/// The desktop's sync cryptography (src/sync/crypto.rs), byte for byte:
/// - items are sealed with ChaCha20-Poly1305 under the 32-byte vault key, stored as
///   base64(nonce ‖ ciphertext ‖ tag), with `kind/id` as associated data;
/// - the recovery key is 20 bytes shown in Crockford base32 as 8 groups of 4;
/// - pairing is hybrid X25519 + ML-KEM-768 (post-quantum): HKDF-SHA256 over both secrets, salt
///   "owner_pub|joiner_pub", info "pair-x25519-mlkem768". A public part is
///   `x25519.mlkem` (base64, joined by a dot): the owner's ML-KEM encapsulation key, or the
///   joiner's ciphertext.
class SyncCrypto {
  static final _aead = Chacha20.poly1305Aead();
  static final _rnd = Random.secure();

  static Uint8List random(int n) => Uint8List.fromList(List<int>.generate(n, (_) => _rnd.nextInt(256)));

  static String sha256Hex(List<int> data) => hash.sha256.convert(data).toString();

  /// The 24-hex-character hash of an item's JSON.
  static String itemHash(String json) => sha256Hex(utf8.encode(json)).substring(0, 24);

  static Future<String> seal(List<int> key, String aad, List<int> plain) async {
    final box = await _aead.encrypt(plain, secretKey: SecretKey(key), nonce: random(12), aad: utf8.encode(aad));
    return base64Encode([...box.nonce, ...box.cipherText, ...box.mac.bytes]);
  }

  static Future<Uint8List> open(List<int> key, String aad, String sealed) async {
    final raw = base64Decode(sealed.trim());
    if (raw.length < 12 + 16) throw const FormatException('sealed data is too short');
    final box = SecretBox(raw.sublist(12, raw.length - 16), nonce: raw.sublist(0, 12), mac: Mac(raw.sublist(raw.length - 16)));
    try {
      return Uint8List.fromList(await _aead.decrypt(box, secretKey: SecretKey(key), aad: utf8.encode(aad)));
    } on SecretBoxAuthenticationError {
      throw const FormatException('could not decrypt (wrong key?)');
    }
  }

  static Future<Uint8List> hkdf32(List<int> salt, List<int> ikm, String info) async {
    final k = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(secretKey: SecretKey(ikm), nonce: salt, info: utf8.encode(info));
    return Uint8List.fromList(await k.extractBytes());
  }

  // --- recovery key ------------------------------------------------------------------------

  static const _crockford = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  static String recoveryText(List<int> secret) {
    var bits = 0, n = 0;
    final chars = StringBuffer();
    for (final b in secret) {
      bits = ((bits << 8) | b) & 0xFFFFFF;
      n += 8;
      while (n >= 5) {
        n -= 5;
        chars.write(_crockford[(bits >> n) & 31]);
      }
    }
    final s = chars.toString();
    return [for (var i = 0; i < s.length; i += 4) s.substring(i, min(i + 4, s.length))].join('-');
  }

  static Uint8List recoveryParse(String text) {
    var bits = 0, n = 0, count = 0;
    final out = <int>[];
    for (var c in text.toUpperCase().split('')) {
      c = switch (c) { 'O' => '0', 'I' || 'L' => '1', 'U' => 'V', _ => c };
      if (c == '-' || c.trim().isEmpty) continue;
      final v = _crockford.indexOf(c);
      if (v < 0) throw FormatException('"$c" is not part of a recovery key');
      count++;
      bits = ((bits << 5) | v) & 0xFFFF;
      n += 5;
      if (n >= 8) {
        n -= 8;
        out.add((bits >> n) & 0xFF);
      }
    }
    if (count != 32 || out.length != 20) throw const FormatException('A recovery key has 32 characters (8 groups of 4).');
    return Uint8List.fromList(out);
  }

  /// (login secret for the server, key that wraps the vault key)
  static Future<(String, Uint8List)> recoveryParts(List<int> secret) async {
    final salt = utf8.encode('octerm-sync');
    final auth = await hkdf32(salt, secret, 'recovery auth');
    final wrap = await hkdf32(salt, secret, 'recovery wrap');
    return (base64Url.encode(auth).replaceAll('=', ''), wrap);
  }

  // --- pairing -----------------------------------------------------------------------------

  static final _x = X25519();

  static const oldPeer = 'The other device runs an older Octerm without post-quantum pairing. Update Octerm on both devices.';
  static const badKey = 'The other device sent a bad pairing key.';

  static Future<(SimpleKeyPair, String)> _x25519() async {
    final kp = await _x.newKeyPair();
    final pub = await kp.extractPublicKey();
    return (kp, base64Encode(pub.bytes));
  }

  /// The owner's side: an X25519 key and an ML-KEM-768 key pair.
  static Future<PairEphemeral> ephemeral() async {
    final (kp, x) = await _x25519();
    final (ek, dk) = MlKem768.generate();
    return PairEphemeral._(kp, '$x.${base64Encode(ek)}', dk: dk);
  }

  /// The joiner's side, answering the owner's public part [ownerPub].
  static Future<PairEphemeral> ephemeralFor(String ownerPub) async {
    final dot = ownerPub.indexOf('.');
    if (dot < 0) throw SyncError(oldPeer);
    (Uint8List, Uint8List) kem;
    try {
      kem = MlKem768.encapsulate(base64Decode(ownerPub.substring(dot + 1)));
    } catch (_) {
      throw SyncError(badKey);
    }
    final (kp, x) = await _x25519();
    return PairEphemeral._(kp, '$x.${base64Encode(kem.$1)}', pq: kem.$2);
  }

  static String checkCode(String ownerPub, String joinerPub) {
    final d = hash.sha256.convert(utf8.encode('$ownerPub|$joinerPub')).bytes;
    final v = ((d[0] << 24) | (d[1] << 16) | (d[2] << 8) | d[3]) % 1000000;
    return '${(v ~/ 1000).toString().padLeft(3, '0')} ${(v % 1000).toString().padLeft(3, '0')}';
  }

  /// The key both sides arrive at, from the X25519 and the ML-KEM secrets together.
  static Future<Uint8List> pairKey(PairEphemeral mine, String peerPub, String ownerPub, String joinerPub) async {
    final dot = peerPub.indexOf('.');
    if (dot < 0) throw SyncError(oldPeer);
    final Uint8List pq;
    if (mine._dk != null) {
      try {
        pq = MlKem768.decapsulate(mine._dk, base64Decode(peerPub.substring(dot + 1)));
      } catch (_) {
        throw SyncError(badKey);
      }
    } else if (mine._pq != null) {
      pq = mine._pq;
    } else {
      throw SyncError('pairing state is incomplete');
    }
    final shared = await _x.sharedSecretKey(
      keyPair: mine._x,
      remotePublicKey: SimplePublicKey(base64Decode(peerPub.substring(0, dot)), type: KeyPairType.x25519),
    );
    final ikm = [...await shared.extractBytes(), ...pq];
    return hkdf32(utf8.encode('$ownerPub|$joinerPub'), ikm, 'pair-x25519-mlkem768');
  }
}

/// One side of a pairing (see [SyncCrypto.ephemeral] and [SyncCrypto.ephemeralFor]).
class PairEphemeral {
  final SimpleKeyPair _x;
  final String public;

  /// The owner's ML-KEM decapsulation key.
  final Uint8List? _dk;

  /// The joiner's ML-KEM shared secret.
  final Uint8List? _pq;
  // ignore: prefer_initializing_formals
  PairEphemeral._(this._x, this.public, {Uint8List? dk, Uint8List? pq})
      // ignore: prefer_initializing_formals
      : _dk = dk,
        // ignore: prefer_initializing_formals
        _pq = pq;
}
