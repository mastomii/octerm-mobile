import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/background.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('answering the notification prompt cannot restart a closed session service', () async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final permission = Completer<Map<int, int>>();
    final counts = <int>[];
    messenger.setMockMethodCallHandler(const MethodChannel('flutter.baseflow.com/permissions/methods'), (call) async {
      return permission.future;
    });
    messenger.setMockMethodCallHandler(const MethodChannel('octerm/background'), (call) async {
      counts.add(call.arguments['count'] as int);
      return true;
    });

    final opening = Background.updateAndroid(terminals: 1, files: 0);
    await Background.updateAndroid(terminals: 0, files: 0);
    permission.complete({Permission.notification.value: PermissionStatus.granted.index});
    await opening;
    expect(counts, [0]);
    await Background.updateAndroid(terminals: 0, files: 1);
    expect(counts, [0, 1]);
  });
}
