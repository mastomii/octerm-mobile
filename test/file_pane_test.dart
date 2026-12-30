import 'dart:async';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/app_state.dart';
import 'package:octerm_mobile/files/fs.dart';
import 'package:octerm_mobile/main.dart';
import 'package:octerm_mobile/model.dart';
import 'package:octerm_mobile/ssh/session.dart';
import 'package:octerm_mobile/theme.dart';
import 'package:octerm_mobile/ui/file_pane.dart';
import 'package:octerm_mobile/ui/sftp_page.dart';

class _Client extends Fake implements SSHClient {
  bool closed = false;
  @override
  Future<void> close() async => closed = true;
}

class _Connector extends Fake implements Connector {
  final pending = Completer<SSHClient>();
  @override
  Future<SSHClient> open(Host h, {Set<String>? seen, void Function(SSHClient)? onClient}) => pending.future;
}

class _State extends AppState {
  final connection = _Connector();
  @override
  Connector connector() => connection;
}

class _Fs extends Fake implements Fs {
  final pending = Completer<List<FsEntry>>();
  @override
  Future<List<FsEntry>> list(String dir) => pending.future;
}

void main() {
  testWidgets('leaving Files while connecting releases a late SSH client', (t) async {
    final state = _State();
    await t.pumpWidget(AppScope(
      state: state,
      child: MaterialApp(theme: buildTheme(Brightness.light), home: FileManagerPage(host: Host.blank())),
    ));
    await t.pumpWidget(const SizedBox());
    final client = _Client();
    state.connection.pending.complete(client);
    await t.pump();
    expect(client.closed, isTrue);
    expect(state.fileLinks, 0);
  });

  test('leaving a pane during listing does not notify after disposal', () async {
    final fs = _Fs();
    final c = PaneController(fs, 'Server');
    final result = c.open('/');
    c.dispose();
    fs.pending.complete([]);
    await result;
  });
}
