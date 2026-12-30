import 'dart:async';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/app_state.dart';
import 'package:octerm_mobile/main.dart';
import 'package:octerm_mobile/theme.dart';
import 'package:octerm_mobile/ui/sftp_page.dart';

class _File extends Fake implements SftpFile {
  _File(this.bytes);
  List<int> bytes;
  final written = Completer<void>();

  @override
  Future<Uint8List> readBytes({int? length, int offset = 0}) async => Uint8List.fromList(bytes);

  @override
  Future<void> writeBytes(Uint8List data, {int offset = 0, int chunkSize = 32768, int maxPendingRequests = 64}) {
    bytes = data;
    return written.future;
  }

  @override
  Future<void> close() async {}
}

class _Server extends Fake implements SftpClient {
  _Server(this.file);
  final _File file;

  @override
  Future<SftpFile> open(String path, {SftpFileOpenMode mode = SftpFileOpenMode.read}) async => file;
}

Future<void> _openEditor(WidgetTester t, _File file) async {
  await t.pumpWidget(AppScope(
    state: AppState(),
    child: MaterialApp(theme: buildTheme(Brightness.light), home: RemoteEditor(sftp: _Server(file), path: '/note')),
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('typing during a delayed save leaves the new edit dirty', (t) async {
    final file = _File([65]);
    await _openEditor(t, file);
    await t.enterText(find.byType(TextField), 'B');
    await t.pump();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.tap(find.text('Overwrite'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'C');
    file.written.complete();
    await t.pumpAndSettle();
    expect(file.bytes, [66]);
    expect(find.text('note •'), findsOneWidget);
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save')).onPressed, isNotNull);
  });

  testWidgets('invalid UTF-8 cannot be saved over the original', (t) async {
    await _openEditor(t, _File([0xff, 0xfe]));
    expect(find.text('Only UTF-8 text files can be edited.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('save preserves a UTF-8 byte order mark', (t) async {
    final file = _File([0xef, 0xbb, 0xbf, 65])..written.complete();
    await _openEditor(t, file);
    expect(find.text('A'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'B');
    await t.pump();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.tap(find.text('Overwrite'));
    await t.pumpAndSettle();
    expect(file.bytes, [0xef, 0xbb, 0xbf, 66]);
  });
}
