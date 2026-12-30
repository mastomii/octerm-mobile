import 'dart:async';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/model.dart';
import 'package:octerm_mobile/ssh/session.dart';

class _Connector implements Connector {
  final result = Completer<SSHClient>();

  @override
  Future<SSHClient> open(Host h, {Set<String>? seen, void Function(SSHClient)? onClient}) => result.future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client implements SSHClient {
  bool closed = false;
  bool shellRequested = false;
  final shellResult = Completer<SSHSession>();

  @override
  Future<void> close() async => closed = true;

  @override
  Future<SSHSession> shell({SSHPtyConfig? pty, SSHX11Config? x11, Map<String, String>? environment}) {
    shellRequested = true;
    return shellResult.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Connector connector;
  late _Client client;
  late TermSession session;

  setUp(() {
    connector = _Connector();
    client = _Client();
    session = TermSession(Host(id: 'host'), connector);
  });

  test('closing during connection discards the late client without starting a shell', () async {
    final connecting = session.connect();
    session.disconnect();
    session.dispose();
    connector.result.complete(client);
    await connecting;
    expect(session.state, SessionState.closed);
    expect(client.closed, isTrue);
    expect(client.shellRequested, isFalse);
  });

  test('closing a local terminal during preparation ignores late completion', () async {
    final local = TermSession.local();
    final connecting = local.connect();
    local.disconnect();
    local.dispose();
    await connecting;
    expect(local.state, SessionState.closed);
  });

  test('closing during shell setup ignores late errors', () async {
    final connecting = session.connect();
    connector.result.complete(client);
    await Future<void>.delayed(Duration.zero);
    expect(client.shellRequested, isTrue);
    session.disconnect();
    session.dispose();
    client.shellResult.completeError(StateError('cancelled'));
    await connecting;
    expect(session.state, SessionState.closed);
    expect(client.closed, isTrue);
  });

  test('failed shell setup closes the authenticated client', () async {
    final connecting = session.connect();
    connector.result.complete(client);
    await Future<void>.delayed(Duration.zero);
    client.shellResult.completeError(StateError('shell unavailable'));
    await connecting;
    expect(session.state, SessionState.failed);
    expect(session.error, 'shell unavailable');
    expect(client.closed, isTrue);
    session.dispose();
  });
}
