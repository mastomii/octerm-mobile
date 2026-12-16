import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/sync/mlkem.dart';

String hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('FIPS 202 digests', () {
    final e = Uint8List(0);
    expect(hex(Keccak.sha3_256(e)), 'a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a');
    expect(hex(Keccak.sha3_512(e)),
        'a69f73cca23a9ac5c8b567dc185a756e97c982164fe25859e0d1dcc1475c80a615b2123af1f5f94c11e3e9402c3ac558f500199d95b6d3e301758586281dcd26');
    expect(hex(Keccak.shake128(e, 32)), '7f9c2ba4e88f827d616045507605853ed73b8093f6efbc88eb1a6eacfa66ef26');
    expect(hex(Keccak.shake256(e, 32)), '46b9dd2b0ba88d13233b3feb743eeb243fcd52ea62b81b82b50c27646ed5762f');
    expect(hex(Keccak.sha3_256(Uint8List.fromList(utf8.encode('abc')))), '3a985da74fe225b2045c172d6bd390bd855f086e3e9d525b46bfe24511431532');
    // Longer than one block, and a squeeze past one block.
    final long = Uint8List.fromList(List.filled(200, 0xa3));
    expect(hex(Keccak.sha3_256(long)), '79f38adec5c20307a98ef76e8324afbfd46cfd81b22e3973c65fa1bd9de31787');
    expect(Keccak.shake128(e, 400).length, 400);
    final reader = Keccak.shake128Reader(e)..read(168);
    expect(hex(reader.read(32)), hex(Keccak.shake128(e, 200).sublist(168, 200)));
  });

  test('ML-KEM-768 round trip and implicit rejection', () {
    final (ek, dk) = MlKem768.generate();
    expect(ek.length, 1184);
    expect(dk.length, 2400);
    final (ct, ss) = MlKem768.encapsulate(ek);
    expect(ct.length, 1088);
    expect(MlKem768.decapsulate(dk, ct), ss);
    final bad = Uint8List.fromList(ct)..[5] ^= 1;
    final other = MlKem768.decapsulate(dk, bad);
    expect(other, isNot(ss));
    expect(other.length, 32);
  });
}
