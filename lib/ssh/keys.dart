import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:cryptography/cryptography.dart';
import 'package:dartssh2/dartssh2.dart';

import '../model.dart';

/// `SHA256:…` the way OpenSSH (and the desktop app) prints a key fingerprint.
String sha256Fingerprint(Uint8List blob) => 'SHA256:${base64Encode(c.sha256.convert(blob).bytes).replaceAll('=', '')}';

String _algoName(String type) {
  if (type.contains('ed25519')) return 'ED25519';
  if (type.startsWith('ecdsa')) return 'ECDSA';
  if (type.contains('rsa')) return 'RSA';
  return type.toUpperCase();
}

String _typeOfBlob(Uint8List blob) {
  try {
    return SSHHostKey.getType(blob);
  } catch (_) {
    return 'ssh-key';
  }
}

class KeyImportError implements Exception {
  final String message;
  final bool needsPassphrase;
  KeyImportError(this.message, {this.needsPassphrase = false});
  @override
  String toString() => message;
}

/// Parse private key text (OpenSSH, PEM RSA/EC) and fill in a key record.
SshKey importKey(String privateText, {String label = '', String passphrase = '', bool savePassphrase = true}) {
  final text = privateText.trim();
  if (text.isEmpty) throw KeyImportError('Paste a private key first.');
  bool encrypted;
  try {
    encrypted = SSHKeyPair.isEncryptedPem(text);
  } catch (_) {
    throw KeyImportError('That does not look like a private key (OpenSSH or PEM).');
  }
  if (encrypted && passphrase.isEmpty) {
    throw KeyImportError('This key is protected by a passphrase.', needsPassphrase: true);
  }
  List<SSHKeyPair> pairs;
  try {
    pairs = SSHKeyPair.fromPem(text, encrypted ? passphrase : null);
  } catch (_) {
    throw KeyImportError(encrypted ? 'Wrong passphrase.' : 'The key could not be read.', needsPassphrase: encrypted);
  }
  if (pairs.isEmpty) throw KeyImportError('No key found in that text.');
  final pair = pairs.first;
  final blob = pair.toPublicKey().encode();
  final type = _typeOfBlob(blob);
  final comment = pair.comment ?? '';
  return SshKey(
    id: newId('key'),
    label: label.isNotEmpty ? label : (comment.isNotEmpty ? comment : '${_algoName(type)} key'),
    algorithm: _algoName(type),
    private: '$text\n',
    public: '$type ${base64Encode(blob)}${comment.isNotEmpty ? ' $comment' : ''}',
    fingerprint: sha256Fingerprint(blob),
    passphrase: encrypted && savePassphrase ? passphrase : '',
    encrypted: encrypted,
    comment: comment,
  );
}

/// A new Ed25519 key in OpenSSH format.
Future<SshKey> generateEd25519({String label = '', String comment = 'octerm-mobile', String passphrase = ''}) async {
  final kp = await Ed25519().newKeyPair();
  final seed = Uint8List.fromList(await kp.extractPrivateKeyBytes());
  final pub = Uint8List.fromList((await kp.extractPublicKey()).bytes);
  final pair = OpenSSHEd25519KeyPair(pub, Uint8List.fromList([...seed, ...pub]), comment);
  final pem = pair.toPem(passphrase: passphrase.isEmpty ? null : passphrase);
  final blob = pair.toPublicKey().encode();
  return SshKey(
    id: newId('key'),
    label: label.isEmpty ? 'Ed25519 key' : label,
    algorithm: 'ED25519',
    private: pem.endsWith('\n') ? pem : '$pem\n',
    public: 'ssh-ed25519 ${base64Encode(blob)} $comment',
    fingerprint: sha256Fingerprint(blob),
    passphrase: passphrase,
    encrypted: passphrase.isNotEmpty,
    comment: comment,
  );
}

/// Key pairs to authenticate with, or null when a passphrase is still needed.
List<SSHKeyPair>? keyPairs(SshKey k, [String? passphrase]) {
  final pass = (passphrase ?? k.passphrase);
  final enc = k.encrypted || SSHKeyPair.isEncryptedPem(k.private);
  if (enc && pass.isEmpty) return null;
  return SSHKeyPair.fromPem(k.private, enc ? pass : null);
}
