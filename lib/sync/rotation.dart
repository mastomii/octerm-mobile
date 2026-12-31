part of 'sync.dart';

extension VaultRotation on SyncState {
  Future<Map> _vault(String action, Map<String, dynamic> body) async => await worker.post('/v1/vault/$action', body) as Map;

  void _accept(Map response, Uint8List next) {
    final version = response['epoch'] as int;
    if (version < epoch || next.length != 32 || (version > 1 && response['digest'] != SyncCrypto.sha256Hex(next))) {
      throw SyncError('Vault key verification failed.');
    }
    key = next;
    epoch = version;
  }

  Future<void> refreshVault(Future<void> Function() save) async {
    if (await worker.version() < 6) {
      if (epoch > 1) throw SyncError('Update the sync server before syncing this vault.');
      return;
    }
    final v = await _vault('status', {});
    if (v['pending'] == true) throw SyncError('Finish Rotate vault key on the main device to resume sync.');
    final version = v['epoch'] as int;
    var next = key;
    if (version > epoch && v['digest'] != SyncCrypto.sha256Hex(key)) {
      final parts = (v['envelope'] as String? ?? '').split('.');
      if (parts.length != 2 || recipientSeed == null) throw SyncError('Use Unlock vault key with your recovery key to resume sync.');
      final (_, dk) = MlKem768.generate(seed: recipientSeed);
      final ss = MlKem768.decapsulate(dk, base64Decode(parts.first));
      next = await SyncCrypto.open(ss, 'vault/$version/$deviceId', parts.last);
    }
    _accept(v, next);
    if (v['pub'] == null) {
      recipientSeed ??= SyncCrypto.random(64);
      await save();
      final (ek, _) = MlKem768.generate(seed: recipientSeed);
      final pub = base64Encode(ek);
      final proof = await SyncCrypto.seal(key, 'register/$epoch/$deviceId/$pub', Uint8List(32));
      await _vault('register', {'pub': pub, 'proof': proof});
    }
  }

  Future<void> unlockVault(String recovery) async {
    final (auth, wrap) = await SyncCrypto.recoveryParts(_recoverySecret(recovery));
    final v = await _vault('unlock', {'auth': auth});
    _accept(v, await SyncCrypto.open(wrap, 'recovery', v['wrapped'] as String));
  }

  // Rotate every live blob, including desktop-only access logs. Never reset local hashes.
  Future<void> rotateVault(String recovery, String target) async {
    if (await worker.version() < 6) throw SyncError('Update the sync server from your computer before rotating the vault key.');
    await unlockVault(recovery);
    final (auth, wrap) = await SyncCrypto.recoveryParts(_recoverySecret(recovery));
    final start = await _vault('begin', {'auth': auth, 'target': target});
    final job = start['job'] as String;
    final next = SyncCrypto.random(32);
    final version = epoch + 1;
    final keys = <Map<String, String>>[];
    for (final r in start['recipients'] as List) {
      final id = r['device'] as String;
      final pub = r['pub'] as String;
      await SyncCrypto.open(key, 'register/$epoch/$id/$pub', r['proof'] as String);
      final (ct, ss) = MlKem768.encapsulate(base64Decode(pub));
      final blob = await SyncCrypto.seal(ss, 'vault/$version/$id', next);
      final proof = await SyncCrypto.seal(next, 'register/$version/$id/$pub', Uint8List(32));
      keys.add({'device': id, 'envelope': '${base64Encode(ct)}.$blob', 'proof': proof});
    }
    var since = 0;
    while (true) {
      final page = await _vault('page', {'job': job, 'since': since});
      final rows = page['items'] as List;
      if (rows.isEmpty) break;
      final items = <Map<String, dynamic>>[];
      for (final row in rows) {
        final rev = row['rev'] as int;
        if (rev <= since) throw SyncError('Invalid vault revision.');
        since = rev;
        final aad = '${row['kind']}/${row['id']}';
        final plain = await SyncCrypto.open(key, aad, row['blob'] as String);
        items.add({'rev': rev, 'blob': await SyncCrypto.seal(next, aad, plain)});
      }
      await _vault('stage', {'job': job, 'items': items});
    }
    await _vault('commit', {'job': job, 'keys': keys, 'auth': auth, 'wrapped': await SyncCrypto.seal(wrap, 'recovery', next), 'digest': SyncCrypto.sha256Hex(next)});
    key = next;
    epoch = version;
  }
}
