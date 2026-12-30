import 'dart:async';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  final names = <SftpName>[];
  @override
  Future<String> absolute(String path) async => '/';

  @override
  Future<List<SftpName>> listdir(String path) async => names;

  @override
  Future<void> close() async {}
}

class _Client extends Fake implements SSHClient {
  final server = _Sftp();
  @override
  Future<SftpClient> sftp() async => server;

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

class _Phone extends LocalFs {
  bool denied = false;
  final ready = Completer<String>();
  final entries = <FsEntry>[];

  @override
  Future<String> home() => ready.future;

  @override
  Future<List<FsEntry>> list(String dir) async {
    if (denied) throw StateError('Permission denied');
    return entries;
  }
}

class _Fs extends Fake implements Fs {
  final pending = Completer<List<FsEntry>>();
  @override
  Future<List<FsEntry>> list(String dir) => pending.future;
}

void main() {
  testWidgets('a failed refresh removes stale actions and offers retry in place', (t) async {
    final phone = _Phone();
    phone.entries.add(const FsEntry(name: 'note', path: '/phone/note', isDir: false));
    final c = PaneController(phone, 'Phone');
    await c.open('/phone');
    c.selectAll();
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(body: FilePane(c: c, onFileTap: (_) {})),
    ));
    await t.pumpAndSettle();
    phone.denied = true;
    await t.drag(find.text('note'), const Offset(0, 400));
    await t.pumpAndSettle();
    expect(c.selecting, isFalse);
    expect(find.text('Permission denied'), findsOneWidget);
    expect(find.text('Empty folder'), findsNothing);
    phone.denied = false;
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(find.text('note'), findsOneWidget);
    expect(c.path, '/phone');
  });

  setUp(() {
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(paths, (_) async => null);
  });

  testWidgets('phone waits for storage before showing its empty or filtered state', (t) async {
    final phone = _Phone();
    final c = PaneController(phone, 'Phone');
    final started = c.start();
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Scaffold(body: FilePane(c: c, onFileTap: (_) {})),
    ));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('Empty folder'), findsNothing);
    phone.ready.complete('/phone');
    await started;
    await t.pumpAndSettle();
    expect(find.text('Empty folder'), findsOneWidget);
    phone.entries.add(const FsEntry(name: '.note', path: '/phone/.note', isDir: false));
    await c.refresh();
    await t.pumpAndSettle();
    await t.tap(find.text('Show hidden files'));
    await t.pumpAndSettle();
    expect(find.text('.note'), findsOneWidget);
    phone.entries.clear();
    await c.refresh();
    await t.pumpAndSettle();
    expect(find.text('New folder'), findsOneWidget);
  });

  for (final dual in [false, true]) {
    testWidgets('${dual ? "SFTP" : "Files"} distinguishes hidden items from an empty folder', (t) async {
      final client = _Client();
      final state = _State()..connection.pending.complete(client);
      await t.pumpWidget(AppScope(
        state: state,
        child: MaterialApp(
          theme: buildTheme(dual ? Brightness.dark : Brightness.light),
          home: dual ? SftpPage(host: Host.blank()) : FileManagerPage(host: Host.blank()),
        ),
      ));
      await t.pumpAndSettle();
      final pane = find.byType(FilePane).last;
      final c = t.widget<FilePane>(pane).c;
      Finder inPane(String label) => find.descendant(of: pane, matching: find.text(label));
      expect(inPane('Empty folder'), findsOneWidget);
      await t.tap(inPane('New folder'));
      await t.pumpAndSettle();
      expect(find.text('Create'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      client.server.names.add(SftpName(filename: '.note', longname: '', attr: SftpFileAttrs()));
      await c.refresh();
      await t.pumpAndSettle();
      expect(inPane('All items are hidden'), findsOneWidget);
      await t.tap(inPane('Show hidden files'));
      await t.pumpAndSettle();
      expect(inPane('.note'), findsOneWidget);
      c.selectAll();
      c.toggleHidden();
      expect(c.selection, isEmpty);
      client.server.names.clear();
      await c.refresh();
      await t.pumpAndSettle();
      expect(inPane('Empty folder'), findsOneWidget);
      expect(inPane('New folder'), findsOneWidget);
    });
  }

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
