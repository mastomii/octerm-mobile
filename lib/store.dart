import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'model.dart';

/// Everything lives in one JSON file in the app's private folder, sealed with ChaCha20-Poly1305
/// under a random key kept in the platform keystore (Android Keystore / iOS Keychain). So
/// passwords and private keys are never on disk in the clear.
class Store {
  static const _keyName = 'octerm.local_key';
  static const _secure = FlutterSecureStorage();
  static final _aead = Chacha20.poly1305Aead();

  late File _file;
  late SecretKey _key;

  Future<Db> open() async {
    final dir = await getApplicationSupportDirectory();
    _file = File('${dir.path}${Platform.pathSeparator}octerm.db');
    var k = await _secure.read(key: _keyName);
    if (k == null) {
      final rnd = Random.secure();
      k = base64Encode(List<int>.generate(32, (_) => rnd.nextInt(256)));
      await _secure.write(key: _keyName, value: k);
    }
    _key = SecretKey(base64Decode(k));
    if (!await _file.exists()) return Db();
    try {
      final raw = await _file.readAsBytes();
      final nonce = raw.sublist(0, 12);
      final mac = raw.sublist(raw.length - 16);
      final cipher = raw.sublist(12, raw.length - 16);
      final plain = await _aead.decrypt(SecretBox(cipher, nonce: nonce, mac: Mac(mac)), secretKey: _key, aad: utf8.encode('octerm-mobile'));
      return Db.fromJson(jsonDecode(utf8.decode(plain)) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('could not read the data file: $e');
      // Keep the unreadable file aside rather than overwrite it.
      try {
        await _file.rename('${_file.path}.broken-${nowMs()}');
      } catch (_) {}
      return Db();
    }
  }

  // --- sync settings (server, device token, vault key, cursor): a second sealed file -----------

  File get _syncFile => File('${_file.parent.path}${Platform.pathSeparator}sync.db');

  Future<Map<String, dynamic>?> readSync() async {
    try {
      if (!await _syncFile.exists()) return null;
      final raw = await _syncFile.readAsBytes();
      final box = SecretBox(raw.sublist(12, raw.length - 16), nonce: raw.sublist(0, 12), mac: Mac(raw.sublist(raw.length - 16)));
      final plain = await _aead.decrypt(box, secretKey: _key, aad: utf8.encode('octerm-sync-state'));
      return jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('could not read sync settings: $e');
      return null;
    }
  }

  Future<void> writeSync(Map<String, dynamic>? state) async {
    if (state == null) {
      if (await _syncFile.exists()) await _syncFile.delete();
      return;
    }
    final box = await _aead.encrypt(utf8.encode(jsonEncode(state)), secretKey: _key, aad: utf8.encode('octerm-sync-state'));
    final tmp = File('${_syncFile.path}.tmp');
    await tmp.writeAsBytes((BytesBuilder()..add(box.nonce)..add(box.cipherText)..add(box.mac.bytes)).toBytes(), flush: true);
    await tmp.rename(_syncFile.path);
  }

  Future<void>? _pending;
  bool _again = false;

  /// Saves; calls that arrive while a save runs are folded into one more save.
  Future<void> save(Db db) async {
    if (_pending != null) {
      _again = true;
      return _pending;
    }
    _pending = _write(db);
    await _pending;
    _pending = null;
    if (_again) {
      _again = false;
      await save(db);
    }
  }

  Future<void> _write(Db db) async {
    final plain = utf8.encode(jsonEncode(db.toJson()));
    final box = await _aead.encrypt(plain, secretKey: _key, aad: utf8.encode('octerm-mobile'));
    final out = BytesBuilder()
      ..add(box.nonce)
      ..add(box.cipherText)
      ..add(box.mac.bytes);
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsBytes(out.toBytes(), flush: true);
    await tmp.rename(_file.path);
  }
}
