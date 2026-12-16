import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/model.dart';
import 'package:octerm_mobile/ssh/keys.dart';

void main() {
  test('host JSON keeps the desktop field order and round-trips byte for byte', () {
    // Exactly what serde_json writes for a desktop `Host`.
    const desktop =
        '{"id":"host-1","label":"web-01","address":"10.0.4.21","port":22,"username":"deploy","group":"grp-1","tags":["prod","web"],'
        '"password":"","key_id":null,"jump_host_id":"host-2","startup_command":"","env":[["LANG","C.UTF-8"]],"agent_forwarding":false,'
        '"keepalive":30,"compression":false,"color_scheme":"","os":"ubuntu","notes":"line\\nnext \\"q\\" é","last_connected":0,"created":1765790000000,"updated":1765790000000}';
    final h = Host.fromJson(jsonDecode(desktop));
    expect(jsonEncode(h.toJson()), desktop);
  });

  test('a desktop backup reads into the phone model', () {
    final db = Db.fromJson({
      'version': 2,
      'hosts': [
        {'id': 'h1', 'address': 'a.example', 'group': 'g1'},
      ],
      'groups': [
        {'id': 'g1', 'name': 'Prod', 'username': 'ops', 'port': 2222, 'key_id': 'k1'},
      ],
      'keys': [
        {'id': 'k1', 'label': 'main'},
      ],
      'settings': {'theme': 'dark'},
    });
    final e = db.effective(db.hosts.first..port = 0);
    expect(e.username, 'ops');
    expect(e.port, 2222);
    expect(e.keyId, 'k1');
    expect(db.groupPath('g1'), 'Prod');
  });

  test('snippet placeholders', () {
    final s = Snippet(id: 's', script: 'journalctl -u {{service}} -n {{ lines }} | grep {{service}}');
    expect(s.variables, ['service', 'lines']);
    expect(s.render({'service': 'nginx', 'lines': '50'}), 'journalctl -u nginx -n {{ lines }} | grep nginx');
  });

  test('generated Ed25519 keys import back with the same fingerprint', () async {
    final k = await generateEd25519(label: 'phone');
    expect(k.public, startsWith('ssh-ed25519 '));
    expect(k.fingerprint, startsWith('SHA256:'));
    final again = importKey(k.private);
    expect(again.fingerprint, k.fingerprint);
    expect(again.algorithm, 'ED25519');
    expect(keyPairs(again), isNotEmpty);
  });

  test('passphrase-protected keys ask for the passphrase', () async {
    final k = await generateEd25519(passphrase: 'hunter2');
    expect(() => importKey(k.private), throwsA(isA<KeyImportError>().having((e) => e.needsPassphrase, 'needs', true)));
    expect(importKey(k.private, passphrase: 'hunter2').encrypted, isTrue);
    expect(keyPairs(SshKey(id: 'x', private: k.private, encrypted: true)), isNull);
  });
}
