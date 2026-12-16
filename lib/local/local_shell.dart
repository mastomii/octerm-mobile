import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../model.dart';

/// The phone's own shell, set up the way Termux sets up its home: a private home folder that
/// survives restarts, a short prompt, a few aliases and a welcome note. It runs Android's
/// `/system/bin/sh` (mksh) with the toybox commands every Android ships.
class LocalShell {
  static const hostId = 'local';
  static const shell = '/system/bin/sh';

  /// The pseudo-server a local session shows in the app.
  static Host host() => Host(id: hostId, label: 'Local terminal', address: 'this phone', os: 'android');

  static bool get supported => Platform.isAndroid || Platform.isLinux || Platform.isMacOS;

  /// Creates the home folder and its start-up file on first use; returns the environment.
  static Future<({String home, Map<String, String> env, String executable, List<String> args})> prepare() async {
    final base = await getApplicationSupportDirectory();
    final home = Directory('${base.path}/home');
    final tmp = Directory('${base.path}/tmp');
    await home.create(recursive: true);
    await tmp.create(recursive: true);
    final rc = File('${home.path}/.octermrc');
    // Rewritten on every start so an app update brings a fixed version; the user's own lines go
    // in ~/.shrc, which is never touched.
    await rc.writeAsString(_rc);
    final user = File('${home.path}/.shrc');
    if (!await user.exists()) {
      await user.writeAsString('# Your own aliases and settings. Read by every new local terminal.\n');
    }
    await _linkStorage(home.path);
    final android = Platform.isAndroid;
    final env = <String, String>{
      'HOME': home.path,
      'TMPDIR': tmp.path,
      'TERM': 'xterm-256color',
      'COLORTERM': 'truecolor',
      'LANG': 'en_US.UTF-8',
      'ENV': rc.path,
      'SHELL': android ? shell : (Platform.environment['SHELL'] ?? '/bin/sh'),
      'PATH': android ? '/system/bin:/system/xbin:/vendor/bin:/product/bin' : (Platform.environment['PATH'] ?? '/usr/bin:/bin'),
      if (android) ...{
        'ANDROID_ROOT': Platform.environment['ANDROID_ROOT'] ?? '/system',
        'ANDROID_DATA': Platform.environment['ANDROID_DATA'] ?? '/data',
        'EXTERNAL_STORAGE': Platform.environment['EXTERNAL_STORAGE'] ?? '/sdcard',
      },
    };
    final exe = android ? shell : env['SHELL']!;
    return (home: home.path, env: env, executable: exe, args: const <String>['-i']);
  }

  /// Removes the home folder and its temp folder.
  static Future<void> erase() async {
    final base = await getApplicationSupportDirectory();
    // Remove the links to shared storage first, so nothing can walk through them.
    for (final l in ['shared', 'downloads']) {
      try {
        final link = Link('${base.path}/home/storage/$l');
        if (await link.exists()) await link.delete();
      } catch (_) {}
    }
    for (final d in ['home', 'tmp']) {
      try {
        final dir = Directory('${base.path}/$d');
        if (await dir.exists()) await dir.delete(recursive: true);
      } catch (_) {}
    }
  }

  /// `~/storage/shared` points at the phone's shared storage, as in Termux. Reading it needs
  /// the "All files access" permission, which the file manager asks for.
  static Future<void> _linkStorage(String home) async {
    if (!Platform.isAndroid) return;
    try {
      final dir = Directory('$home/storage');
      await dir.create();
      final link = Link('${dir.path}/shared');
      if (!await link.exists()) await link.create('/storage/emulated/0');
      final dl = Link('${dir.path}/downloads');
      if (!await dl.exists()) await dl.create('/storage/emulated/0/Download');
    } catch (_) {}
  }

  static const _rc = r'''
# Octerm local terminal start-up. Rewritten by the app; put your own lines in ~/.shrc.
_octerm_pwd() { case "$PWD" in "$HOME") echo "~";; "$HOME"/*) echo "~${PWD#$HOME}";; *) echo "$PWD";; esac; }
_E="$(printf '\033')"; _D="$(printf '\001')"; _R="$(printf '\r')"
# mksh: a first character followed by CR marks where the invisible colour codes start and end.
PS1="${_D}${_R}${_D}${_E}[32m${_D}"'$(_octerm_pwd)'"${_D}${_E}[0m${_D} \$ "
alias ls='ls --color=auto'
alias ll='ls -lh'
alias la='ls -lah'
alias ..='cd ..'
alias cls='clear'
cd "$HOME" 2>/dev/null
if [ -z "$OCTERM_QUIET" ]; then
  printf '\033[1;32mOcterm local terminal\033[0m\n'
  printf 'The phone'"'"'s own shell. ~ is kept until\nthe app is removed.\n\n'
  printf '  ~/storage/shared     phone storage\n'
  printf '  ~/storage/downloads  Downloads\n'
  printf '  ~/.shrc              your aliases\n\n'
fi
[ -f "$HOME/.shrc" ] && . "$HOME/.shrc"
''';
}
