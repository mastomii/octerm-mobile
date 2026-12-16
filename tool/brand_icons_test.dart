// Writes the legacy launcher PNGs (Android 7 and older-style launchers) from the same painter the
// app uses for its logo. Run after changing the mark:
//   flutter test tool/brand_icons_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/ui/brand.dart';

void main() {
  test('write launcher icons', () async {
    const sizes = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
    for (final e in sizes.entries) {
      final px = e.value.toDouble();
      final rec = ui.PictureRecorder();
      const MarkPainter(color: Brand.mint, tile: true).paint(Canvas(rec), Size.square(px));
      final img = await rec.endRecording().toImage(e.value, e.value);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('android/app/src/main/res/mipmap-${e.key}/ic_launcher.png').writeAsBytesSync(png!.buffer.asUint8List());
    }
  });
}
