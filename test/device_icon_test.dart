import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/model.dart';
import 'package:octerm_mobile/ui/more_page.dart';
import 'package:octerm_mobile/ui/sync_page.dart';

void main() {
  test('device kinds are guessed from their names', () {
    expect(deviceIcon('Samsung S25 Edge'), Icons.smartphone_rounded);
    expect(deviceIcon('Android Emulator'), Icons.smartphone_rounded);
    expect(deviceIcon('Pixel 9'), Icons.smartphone_rounded);
    expect(deviceIcon('Workstation-pc'), Icons.computer_rounded);
    expect(deviceIcon('MacBook Air'), Icons.computer_rounded);
    expect(deviceIcon('iPad'), Icons.tablet_android_rounded);
    expect(deviceIcon('Desk'), Icons.devices_rounded);
  });

  test('the same trusted key from two devices shows once', () {
    KnownHost k(String id, String host, String fp, int added) =>
        KnownHost(id: id, host: host, port: 22, keyType: 'ssh-ed25519', keyBase64: '', fingerprint: fp, added: added);
    final g = trustedKeys([k('a', '10.0.0.1', 'SHA256:x', 9), k('b', '10.0.0.1', 'SHA256:x', 6), k('c', '10.0.0.1', 'SHA256:y', 1), k('d', '10.0.0.2', 'SHA256:x', 1)]);
    expect(g.length, 3);
    expect(g.first.map((x) => x.id), ['b', 'a']);
  });
}
