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

class _Sftp extends Fake implements SftpClient {
  @override
  Future<String> absolute(String path) async => '/';

  @override
  Future<List<SftpName>> listdir(String path) async => [];

  @override
  Future<void> close() async {}
}

class _Client extends Fake implements SSHClient {
  @override
  Future<SftpClient> sftp() async => _Sftp();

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
  @override
  void holdFiles(bool open) => fileLinks += open ? 1 : -1;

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
  testWidgets('all single-file actions fit a narrow phone', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.reset);
    final state = _State()..connection.pending.complete(_Client());
    await t.pumpWidget(AppScope(
      state: state,
      child: MaterialApp(theme: buildTheme(Brightness.light), home: SftpPage(host: Host.blank())),
    ));
    await t.pumpAndSettle();
    final remote = t.widgetList<FilePane>(find.byType(FilePane)).last.c;
    const entry = FsEntry(name: 'note', path: '/note', isDir: false);
    remote.entries = [entry];
    remote.toggle(entry);
    await t.pumpAndSettle();
    for (final action in ['Rename', 'Edit', 'Delete', 'Download']) {
      expect(find.byTooltip(action), findsOneWidget);
    }
  });

  testWidgets('stacked SFTP stays usable on a short landscape display', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(640, 300);
    addTearDown(t.view.reset);
    final state = _State()..connection.pending.complete(_Client());
    state.settings.sftpLayout = 'stack';
    await t.pumpWidget(AppScope(
      state: state,
      child: MaterialApp(theme: buildTheme(Brightness.dark), home: SftpPage(host: Host.blank())),
    ));
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.byType(FilePane), findsNWidgets(2));
  });

  testWidgets('an unknown transfer size displays indeterminate progress', (t) async {
    final state = _State()..connection.pending.complete(_Client());
    await t.pumpWidget(AppScope(
      state: state,
      child: MaterialApp(theme: buildTheme(Brightness.light), home: SftpPage(host: Host.blank())),
    ));
    await t.pump();
    final dynamic page = t.state(find.byType(SftpPage));
    final Transfers transfers = page.transfers;
    final job = TransferJob(upload: true, label: 'empty', targetDir: '/')..state = JobState.running;
    transfers.jobs.add(job);
    transfers.clearFinished();
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(t.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, isNull);
    job.total = 12;
    job.done = 6;
    transfers.clearFinished();
    await t.pump();
    expect(t.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0.5);
  });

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
