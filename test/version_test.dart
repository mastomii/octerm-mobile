import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/version.dart';

void main() {
  test('appVersion matches pubspec.yaml', () {
    final line = File('pubspec.yaml').readAsLinesSync().firstWhere((l) => l.startsWith('version:'));
    expect(line.substring(8).trim().split('+').first, appVersion);
  });
}
