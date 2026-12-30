import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Keeps SSH connections and local shells alive while Octerm is in the background or swiped out
/// of recent apps (Android foreground service with an "N connections open" notification and a
/// Quit action). Does nothing on other platforms.
class Background {
  static const _ch = MethodChannel('octerm/background');
  static String _last = '';
  static bool _askedNotify = false;

  /// The Android API level (0 elsewhere).
  static Future<int> sdk() async {
    if (!Platform.isAndroid) return 0;
    try {
      return await _ch.invokeMethod<int>('sdk') ?? 0;
    } on PlatformException {
      return 0;
    } on MissingPluginException {
      return 0;
    }
  }

  /// Called when "Quit Octerm" is tapped on the notification.
  static void onQuit(Future<void> Function() quit) {
    if (!Platform.isAndroid) return;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'quit') await quit();
      return null;
    });
  }

  /// Ends the app for real: the service, the window and the process (and with them every
  /// session). Swiping the app away does not; only this does.
  static Future<void> exit() async {
    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod('exit');
    } on PlatformException {
      // Nothing to stop.
    }
  }

  static Future<void> update({required int terminals, required int files}) async {
    if (!Platform.isAndroid) return;
    await updateAndroid(terminals: terminals, files: files);
  }

  @visibleForTesting
  static Future<void> updateAndroid({required int terminals, required int files}) async {
    final count = terminals + files;
    final text = [if (terminals > 0) '$terminals terminal${terminals == 1 ? '' : 's'}', if (files > 0) '$files file connection${files == 1 ? '' : 's'}'].join(' · ');
    final key = '$count|$text';
    if (key == _last) return;
    _last = key;
    if (count > 0 && !_askedNotify) {
      _askedNotify = true;
      // Android 13+: without this the notification is hidden, but the service still works.
      try {
        await Permission.notification.request();
      } on PlatformException {
        // A permission dialog may already be open. The service can still run.
      }
      if (_last != key) return; // The session count changed while the prompt was up.
    }
    try {
      await _ch.invokeMethod('update', {'count': count, 'text': count == 0 ? '' : '$text open'});
    } on PlatformException {
      if (_last == key) _last = '';
    }
  }
}
