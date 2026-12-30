import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_pty/flutter_pty.dart';
import 'package:xterm/xterm.dart';

import '../local/local_shell.dart';
import '../model.dart';
import 'keys.dart';

enum SessionState { connecting, connected, closed, failed }

/// What a session needs from the UI while connecting.
abstract class SessionUi {
  /// New or changed server key: true to continue. [trust] is set by the UI when the user chose to
  /// remember the key.
  Future<HostKeyAnswer> verifyHostKey(HostKeyAsk ask);

  /// A password, passphrase or server prompt. Null cancels.
  Future<String?> askSecret({required String title, required String prompt, bool secret = true});
}

class HostKeyAsk {
  final String host;
  final int port;
  final String keyType;
  final String keyBase64;
  final String fingerprint;

  /// Set when a different key of the same type was trusted before.
  final String? previous;
  HostKeyAsk(this.host, this.port, this.keyType, this.keyBase64, this.fingerprint, this.previous);
}

enum HostKeyAnswer { reject, once, trust }

/// Opens an authenticated SSH connection to [h] (already resolved through its groups), going
/// through [jump] first when set.
class Connector {
  final Db db;
  final SessionUi ui;
  final void Function(KnownHost) onTrust;
  final void Function(String line)? log;
  Connector(this.db, this.ui, this.onTrust, {this.log});

  Future<SSHClient> open(Host h, {Set<String>? seen, void Function(SSHClient)? onClient}) async {
    seen ??= {};
    if (!seen.add(h.id)) throw StateError('The jump servers form a loop.');
    // Resolve passphrases before acquiring sockets or jump connections.
    final key = db.key(h.keyId);
    List<SSHKeyPair>? identities;
    if (key != null) {
      identities = keyPairs(key);
      if (identities == null) {
        final pass = await ui.askSecret(title: 'Key passphrase', prompt: 'Passphrase for “${key.label}”');
        if (pass == null) throw StateError('Cancelled');
        try {
          identities = keyPairs(key, pass);
        } catch (_) {
          throw StateError('Wrong passphrase for “${key.label}”.');
        }
      }
    }

    SSHSocket? socket;
    SSHClient? jumpClient;
    SSHClient? client;
    try {
      final jumpHost = db.host(h.jumpHostId);
      if (jumpHost != null && jumpHost.id != h.id) {
        final j = db.effective(jumpHost);
        log?.call('Connecting to jump server ${j.displayLabel}…');
        jumpClient = await open(j, seen: seen, onClient: onClient);
        log?.call('Opening a tunnel to ${h.address}:${h.port}…');
        socket = await jumpClient.forwardLocal(h.address, h.port);
      } else {
        socket = await SSHSocket.connect(h.address, h.port, timeout: const Duration(seconds: 15));
      }
      client = _client(socket, h, identities);
      onClient?.call(client);
      await client.authenticated;
    } catch (_) {
      if (client == null) {
        socket?.destroy();
      } else {
        client.close();
      }
      jumpClient?.close();
      rethrow;
    }
    if (jumpClient != null) {
      unawaited(client.done.then((_) => jumpClient!.close(), onError: (Object _) => jumpClient!.close()));
    }
    return client;
  }

  SSHClient _client(SSHSocket socket, Host h, List<SSHKeyPair>? identities) {
    var passwordUsed = false;
    return SSHClient(
      socket,
      username: h.username,
      identities: identities,
      keepAliveInterval: h.keepalive > 0 ? Duration(seconds: h.keepalive) : null,
      onVerifyHostKeyBlob: (type, _, blob) => _verify(h, type, blob),
      onPasswordRequest: () async {
        if (h.password.isNotEmpty && !passwordUsed) {
          passwordUsed = true;
          return h.password;
        }
        return ui.askSecret(title: 'Password', prompt: '${h.username}@${h.address}');
      },
      onUserInfoRequest: (req) async {
        final answers = <String>[];
        for (final p in req.prompts) {
          if (!p.echo && h.password.isNotEmpty && !passwordUsed && p.promptText.toLowerCase().contains('password')) {
            passwordUsed = true;
            answers.add(h.password);
            continue;
          }
          final a = await ui.askSecret(
            title: req.name.isNotEmpty ? req.name : 'Server asks',
            prompt: [if (req.instruction.isNotEmpty) req.instruction, p.promptText].join('\n'),
            secret: !p.echo,
          );
          if (a == null) return null;
          answers.add(a);
        }
        return answers;
      },
    );
  }

  Future<bool> _verify(Host h, String type, Uint8List blob) async {
    final b64 = base64Encode(blob);
    final fp = sha256Fingerprint(blob);
    final same = db.knownHosts.where((k) => k.host.toLowerCase() == h.address.toLowerCase() && k.port == h.port && k.keyType == type).firstOrNull;
    if (same != null && (same.keyBase64 == b64 || same.fingerprint == fp)) return true;
    final answer = await ui.verifyHostKey(HostKeyAsk(h.address, h.port, type, b64, fp, same?.fingerprint));
    if (answer == HostKeyAnswer.trust) {
      onTrust(KnownHost(id: newId('kh'), host: h.address, port: h.port, keyType: type, keyBase64: b64, fingerprint: fp));
    }
    return answer != HostKeyAnswer.reject;
  }
}

String describeError(Object e) {
  final s = e.toString();
  if (e is SSHAuthFailError || s.contains('SSHAuthFailError')) return 'The server refused the login (wrong user, password or key).';
  if (e is SSHAuthAbortError) return 'Login was cancelled.';
  if (e is SSHHostkeyError || s.contains('Hostkey')) return 'The server key was not accepted.';
  if (s.contains('Connection refused')) return 'Connection refused: nothing is listening on that port.';
  if (s.contains('Failed host lookup') || s.contains('No address associated')) return 'The server name could not be found.';
  if (s.contains('timed out') || s.contains('TimeoutException')) return 'The server did not answer in time.';
  if (s.contains('Network is unreachable')) return 'No network connection.';
  if (e is StateError) return e.message;
  return s.replaceFirst('Exception: ', '');
}

/// One terminal session to a server.
class TermSession extends ChangeNotifier {
  final String id = newId('s');
  final Host host; // effective settings
  final Terminal terminal;
  final Connector? connector;
  final void Function(TermSession)? onConnected;

  /// A shell on this phone instead of an SSH server.
  final bool local;
  Pty? _pty;
  final int started = nowMs();

  SessionState state = SessionState.connecting;
  String? error;
  String title;
  SSHClient? client;
  SSHSession? _shell;
  int bytes = 0;
  int ended = 0;
  int _attempt = 0;

  /// One-shot modifiers armed from the extra-keys bar.
  bool ctrl = false;
  bool alt = false;

  /// Commands to type once the shell is open (a snippet run from the Commands page).
  final List<String> pending = [];

  TermSession(this.host, Connector this.connector, {int maxLines = 10000, this.onConnected})
      : local = false,
        title = host.displayLabel,
        terminal = Terminal(maxLines: maxLines) {
    _wire();
  }

  /// A terminal on the phone's own shell (see [LocalShell]).
  TermSession.local({int maxLines = 10000})
      : local = true,
        connector = null,
        onConnected = null,
        host = LocalShell.host(),
        title = 'Local terminal',
        terminal = Terminal(maxLines: maxLines) {
    _wire();
  }

  void _wire() {
    terminal.onOutput = _input;
    terminal.onResize = (w, h, pw, ph) {
      _shell?.resizeTerminal(w, h, pw, ph);
      _pty?.resize(h, w);
    };
    terminal.onTitleChange = (t) {
      if (t.trim().isNotEmpty) {
        title = t.trim();
        notifyListeners();
      }
    };
  }

  bool get live => state == SessionState.connected;

  void _line(String s, {String color = '90'}) => terminal.write('\x1b[${color}m$s\x1b[0m\r\n');

  Future<void> connect() async {
    if (live || (_attempt != 0 && state == SessionState.connecting)) return;
    final attempt = ++_attempt;
    ended = 0;
    if (local) return _startLocal(attempt);
    state = SessionState.connecting;
    error = null;
    notifyListeners();
    _line('Connecting to ${host.endpoint}…');
    try {
      final c = await connector!.open(host, onClient: (c) {
        if (attempt != _attempt) {
          c.close();
        } else {
          client = c;
        }
      });
      if (attempt != _attempt) {
        c.close();
        return;
      }
      client = c;
      final shell = await c.shell(
        pty: SSHPtyConfig(type: 'xterm-256color', width: terminal.viewWidth, height: terminal.viewHeight),
        environment: {for (final p in host.env) p[0]: p[1]},
      );
      if (attempt != _attempt) {
        shell.close();
        return;
      }
      _shell = shell;
      state = SessionState.connected;
      notifyListeners();
      onConnected?.call(this);
      shell.stdout.cast<List<int>>().transform(const Utf8Decoder(allowMalformed: true)).listen((s) {
        if (attempt != _attempt) return;
        bytes += s.length;
        terminal.write(s);
      });
      shell.stderr.cast<List<int>>().transform(const Utf8Decoder(allowMalformed: true)).listen((s) {
        if (attempt == _attempt) terminal.write(s);
      });
      if (host.startupCommand.trim().isNotEmpty) send('${host.startupCommand.trim()}\r');
      for (final p in pending) {
        send(p);
      }
      pending.clear();
      unawaited(shell.done.then((_) {
        if (attempt == _attempt) _closed();
      }, onError: (Object e) {
        if (attempt == _attempt) _closed(note: describeError(e));
      }));
    } catch (e) {
      if (attempt != _attempt) return;
      client?.close();
      client = null;
      _shell = null;
      state = SessionState.failed;
      error = describeError(e);
      ended = nowMs();
      _line(error!, color: '31');
      notifyListeners();
    }
  }

  Future<void> _startLocal(int attempt) async {
    state = SessionState.connecting;
    error = null;
    notifyListeners();
    try {
      final env = await LocalShell.prepare();
      if (attempt != _attempt) return;
      final pty = Pty.start(
        env.executable,
        arguments: env.args,
        workingDirectory: env.home,
        environment: env.env,
        rows: terminal.viewHeight,
        columns: terminal.viewWidth,
      );
      _pty = pty;
      state = SessionState.connected;
      notifyListeners();
      pty.output.cast<List<int>>().transform(const Utf8Decoder(allowMalformed: true)).listen((s) {
        if (attempt != _attempt) return;
        bytes += s.length;
        terminal.write(s);
      });
      for (final p in pending) {
        send(p);
      }
      pending.clear();
      unawaited(pty.exitCode.then((code) {
        if (attempt != _attempt) return;
        _pty = null;
        _closed(note: code == 0 ? 'Shell exited.' : 'Shell exited with code $code.');
      }));
    } catch (e) {
      if (attempt != _attempt) return;
      state = SessionState.failed;
      error = 'Could not start the shell: $e';
      ended = nowMs();
      _line(error!, color: '31');
      notifyListeners();
    }
  }

  void _closed({String? note}) {
    if (state == SessionState.closed) return;
    state = SessionState.closed;
    ended = nowMs();
    _line('');
    _line(note ?? (local ? 'Shell closed.' : 'Connection closed.'));
    client?.close();
    client = null;
    _shell = null;
    notifyListeners();
  }

  void _input(String data) {
    var d = data;
    if (ctrl && d.length == 1) {
      final c = d.codeUnitAt(0);
      if (c >= 0x40 && c <= 0x7f) {
        d = String.fromCharCode(c & 0x1f);
      } else if (c == 0x20) {
        d = '\x00';
      }
      ctrl = false;
      notifyListeners();
    }
    if (alt && d.isNotEmpty) {
      d = '\x1b$d';
      alt = false;
      notifyListeners();
    }
    send(d);
  }

  void send(String s) {
    if (!live) return;
    final data = Uint8List.fromList(utf8.encode(s));
    if (_pty != null) {
      _pty!.write(data);
      return;
    }
    _shell?.write(data);
  }

  /// Types text as if it were a paste (bracketed when the program asks for it).
  void paste(String s) => terminal.paste(s);

  void toggleCtrl() {
    ctrl = !ctrl;
    notifyListeners();
  }

  void toggleAlt() {
    alt = !alt;
    notifyListeners();
  }

  void key(TerminalKey k) {
    // xterm encodes modifiers itself, so _input must not apply them a second time.
    final (useCtrl, useAlt) = (ctrl, alt);
    ctrl = alt = false;
    terminal.keyInput(k, ctrl: useCtrl, alt: useAlt);
    if (useCtrl || useAlt) notifyListeners();
  }

  Future<String?> detectOs() async {
    if (local) return 'android';
    try {
      final out = await client?.run(r'. /etc/os-release 2>/dev/null && echo "$ID" || uname -s', stderr: false);
      if (out == null) return null;
      final id = utf8.decode(out, allowMalformed: true).trim().split('\n').first.trim().toLowerCase();
      if (id.isEmpty) return null;
      return id == 'darwin' ? 'macos' : id; // the desktop's name for it
    } catch (_) {
      return null;
    }
  }

  void disconnect() {
    _attempt++;
    final pty = _pty;
    _pty = null;
    if (pty != null) {
      try {
        pty.kill(ProcessSignal.sighup);
      } catch (_) {}
    }
    _shell?.close();
    _closed();
  }

  @override
  void dispose() {
    _attempt++;
    try {
      client?.close();
      _pty?.kill(ProcessSignal.sighup);
    } catch (_) {}
    super.dispose();
  }
}
