<div align="center">
<br />
<picture>
  <source media="(prefers-color-scheme: light)" srcset="docs/brand/lockup-light.svg" />
  <img src="docs/brand/lockup-dark.svg" width="360" alt="Octerm" />
</picture>

**Octerm Mobile: SSH terminal, files and a local shell on your phone, synced with your computer.**

**[Google Play](https://play.google.com/store/apps/details?id=id.mastomi.octerm)** &nbsp;·&nbsp; **[Download](#download)** &nbsp;·&nbsp; **[Features](#features)** &nbsp;·&nbsp; **[Sync](#cloud-sync)** &nbsp;·&nbsp; **[Screenshots](#screenshots)** &nbsp;·&nbsp; **[Build](#building-from-source)**

<a href="https://play.google.com/store/apps/details?id=id.mastomi.octerm"><img src="https://play.google.com/intl/en_us/badges/static/images/badges/en_badge_web_generic.png" height="72" alt="Get it on Google Play" /></a>

<table>
<tr>
<td width="33%">
<picture>
  <source media="(prefers-color-scheme: light)" srcset="docs/screenshots/servers-light.png" />
  <img src="docs/screenshots/servers-dark.png" alt="The server list: Home lab, Production and Staging groups, tag chips, and servers with their OS marks" />
</picture>
</td>
<td width="33%">
<picture>
  <source media="(prefers-color-scheme: light)" srcset="docs/screenshots/terminal-light.png" />
  <img src="docs/screenshots/terminal-dark.png" alt="A terminal on web-01 showing systemctl status nginx in colour, with the extra-keys bar below" />
</picture>
</td>
<td width="33%">
<picture>
  <source media="(prefers-color-scheme: light)" srcset="docs/screenshots/sync-light.png" />
  <img src="docs/screenshots/sync-dark.png" alt="Sync: the main device, a laptop and this phone, and the recovery key" />
</picture>
</td>
</tr>
</table>

</div>

<br />

Octerm Mobile 0.3.0 is the phone companion to [Octerm](https://github.com/mastomii/octerm) on Windows, macOS and Linux.
It is a Flutter app with the same look (dark navy or warm light, mint accent), the same data
model and the same sync, so a server added on one shows up on the other. There is no account: data
stays on the phone, sealed with a key in the Android Keystore, and syncs only if you ask it to,
through your own Cloudflare account and end-to-end encrypted.

- **Servers, organised** - groups whose settings servers inherit, tags with filter chips, search,
  sort, quick connect (`user@host:port`), and the mark of each server's OS.
- **A real terminal** - xterm-256color and truecolor, several sessions at once, a bar with the keys a
  phone keyboard lacks, 7 colour schemes. Sessions keep running when the app is hidden or swiped
  away.
- **Every way to log in** - passwords, Ed25519, ECDSA and RSA keys, keyboard-interactive, jump
  servers, startup commands; generate a key and install it on a server in one step.
- **Files** - SFTP with the phone and the server side by side or stacked, and a file manager with a
  text editor on the server.
- **A shell on the phone** - a local terminal with its own home folder and links to your storage,
  Termux-style.
- **Sync you own** - the desktop's end-to-end-encrypted sync; pair with a QR scan, checked with six
  digits, over a post-quantum key exchange.
- **Locked when you want** - a PIN or your fingerprint, with sessions running behind it.

<br />

## Screenshots

<table>
<tr>
<td width="33%">
<picture>
  <source media="(prefers-color-scheme: light)" srcset="docs/screenshots/local-light.png" />
  <img src="docs/screenshots/local-dark.png" alt="The local terminal: welcome text, ll in the home folder, uname and ping" />
</picture>
<p align="center"><sub><b>Local terminal</b> - the phone's own shell</sub></p>
</td>
<td width="33%">
<picture>
  <source media="(prefers-color-scheme: light)" srcset="docs/screenshots/server-form-light.png" />
  <img src="docs/screenshots/server-form-dark.png" alt="Editing db-primary: label, address, port, group and tags, with Login and Advanced tabs" />
</picture>
<p align="center"><sub><b>Server editor</b> - General, Login, Advanced</sub></p>
</td>
<td width="33%">
<picture>
  <source media="(prefers-color-scheme: light)" srcset="docs/screenshots/commands-light.png" />
  <img src="docs/screenshots/commands-dark.png" alt="Saved commands such as Disk usage, Docker cleanup and Follow a service log, with their scripts" />
</picture>
<p align="center"><sub><b>Commands</b> - <code>{{placeholders}}</code> filled in on run</sub></p>
</td>
</tr>
<tr>
<td width="33%">
<picture>
  <source media="(prefers-color-scheme: light)" srcset="docs/screenshots/terminal-light.png" />
  <img src="docs/screenshots/terminal-dark.png" alt="An SSH session on web-01 with coloured output" />
</picture>
<p align="center"><sub><b>Terminal</b> - sticky Ctrl and Alt, arrows, Esc, Tab</sub></p>
</td>
<td width="33%">
<picture>
  <source media="(prefers-color-scheme: light)" srcset="docs/screenshots/sync-light.png" />
  <img src="docs/screenshots/sync-dark.png" alt="Sync settings with three devices, one of them the main device" />
</picture>
<p align="center"><sub><b>Sync</b> - devices and the main device</sub></p>
</td>
<td width="33%">
<picture>
  <source media="(prefers-color-scheme: light)" srcset="docs/screenshots/lock-light.png" />
  <img src="docs/screenshots/lock-dark.png" alt="The lock screen asking for the PIN, two digits entered" />
</picture>
<p align="center"><sub><b>App lock</b> - PIN or fingerprint</sub></p>
</td>
</tr>
</table>

<br />

## Download

**[Get it on Google Play](https://play.google.com/store/apps/details?id=id.mastomi.octerm)** for Android 7.0 or newer.

When Google Play offers an update for your device, Octerm shows a reminder on the unlocked
home screen when no terminal sessions are open. Choose **Open Google Play** to visit the store
or **Not now** to dismiss it. Octerm remembers the version on this phone and only prompts
again for a newer release.

Or get `octerm-<version>-android.apk` from the [latest release](../../releases/latest), or
[build it yourself](#building-from-source); allow installing from your browser or file manager when
Android asks. Builds from here are signed with a different key than the Play one, so remove one before
installing the other.

<br />

## Features

<details>
<summary><b>Servers</b></summary>
<br />

- Group servers, filter by tag, search, sort or duplicate a server. **Clear filters** brings
  back the list when nothing matches.
- Leave the port blank to inherit it from the group or use the app default. An explicit port
  always takes precedence. Groups can also supply a username, password, key and jump server.
- **Quick connect** accepts `user@host`, `user@host:port` and IPv6 addresses. Put brackets around
  an IPv6 address when specifying a port, as in `ops@[2001:db8::1]:2222`.
- Once a server has told Octerm its OS, its tile shows that OS's mark instead of initials (Ubuntu,
  Debian, Raspberry Pi OS, Fedora, Red Hat family, Arch, Manjaro, Alpine, openSUSE, NixOS, BSD,
  macOS, Windows, other Linux), drawn from the desktop's `osicon.rs`; the terminal header shows it
  with the OS name.
- Every delete asks first, and so does every change to something that exists: saving an edited
  server, group, command, tunnel or key name, renaming or overwriting a file, installing a key,
  importing over existing items, closing a live session. Leaving an editor with unsaved changes asks
  whether to discard them.
</details>

<details>
<summary><b>Terminal</b></summary>
<br />

- xterm-256color with truecolor, several sessions open at once, an extra-keys bar (Esc, Tab, sticky
  Ctrl/Alt, arrows, Home/End, PgUp/PgDn, ^C ^D ^Z ^L), paste/copy, text size, 7 colour schemes
  ("Octerm" follows the app theme).
- Login with a password, keys (Ed25519, ECDSA, RSA; OpenSSH or PEM; with or without passphrase),
  keyboard-interactive, jump servers (ProxyJump, chains too), startup command, environment
  variables, keepalive.
- The first connection asks to trust the server key (SHA256, like OpenSSH); a changed key shows the
  old and the new fingerprint. The same key trusted on two devices before they synced is listed once.
- **Background:** while a terminal or file connection is open, a quiet notification keeps it alive
  (Android cuts network for background apps otherwise). The Flutter engine belongs to the app
  process, not the window, so hiding Octerm or swiping it out of recent apps leaves every session
  running; opening it again shows them as they were. Sessions end only when closed, or with **Quit
  Octerm** (More, or the notification's Quit action).
- **Local terminal:** a shell on the phone itself (Sessions → phone icon, or More → Local terminal):
  a private home folder kept until the app is removed, `~/storage/shared` and `~/storage/downloads`
  links, a coloured prompt, `ll`/`la` aliases, your own lines in `~/.shrc`. It runs Android's
  `/system/bin/sh` with the toybox commands every phone has; Android does not let apps run programs
  they download, so there is no package manager.
</details>

<details>
<summary><b>Files and SFTP</b></summary>
<br />

- **SFTP:** phone and server panes side by side or stacked (follows rotation, or pick one; the
  divider drags). Select files or folders and Upload/Download into the folder open on the other
  side; whole folders are copied, with progress and Cancel. The phone pane shows Octerm's own
  folder (on Android 10 and older, all of shared storage once allowed). Files from anywhere else on
  the phone come in with **Upload from phone** (the system picker) and go out with **Save to phone**,
  so Octerm needs no "All files access".
- **File manager** lets you edit UTF-8 text files under 2 MB on the server, save files to your
  phone, rename items, copy paths and create files or folders. Uploads ask before replacing an
  existing file. Renaming stops if another item already has the chosen name.
- If a folder contains only hidden items, choose **Show hidden files** to see them. Hiding
  files again removes them from the selection.
</details>

<details>
<summary><b>Keys, commands, tunnels, history</b></summary>
<br />

- **Keys:** generate Ed25519, import from text or file, and **Install on a server** in one step (logs
  in once, adds the key to `authorized_keys`, switches the server to the key).
- **Commands:** saved commands with `{{name}}` placeholders, run from the list (pick a server) or
  from inside a terminal.
- **Tunnels:** kept and editable; they run on the desktop.
- **History:** closed sessions are logged with duration and bytes.
- **Import & export:** reads Octerm desktop backups (Settings → Backup → Export, with "Include
  secrets" for passwords and keys) and writes the same format back. An import replaces items
  with matching IDs. Octerm warns you if that would erase a saved password, private key or
  passphrase. Importing a matching private key later restores it without changing server links.
</details>

<details>
<summary><b>App lock and look</b></summary>
<br />

- **App lock:** a PIN (4–8 digits) or the fingerprint, one of the two (More → App lock): asked on
  start and when coming back after a chosen time (at once, 1, 5 or 15 minutes); sessions keep
  running behind it. Five wrong PINs start a wait that doubles each further miss. The fingerprint
  prompt falls back to the phone's screen lock. Forgotten PIN: erase this phone's Octerm data and
  start over (sync brings the servers back). The lock's own settings live in secure storage, outside
  the data file, so sync or an import cannot change them.
- **Motion:** on the desktop's timing scale (`lib/ui/motion.dart`): pages slide and fade, tabs fade
  through, dialogs scale in, lists ease in one row after another, cards give under the finger, icons
  that change state spin into the next one, live sessions pulse. Animations are skipped when the
  system asks to remove them.
</details>

<br />

## Cloud sync

Sync is optional and uses the sync server you set up from Octerm on your computer (Settings → Sync
there). On the phone, open **More → Sync**:

1. On the main device, choose **Add a device**. It shows a QR code and a pairing code.
2. On the phone, scan the QR or type the code. Both screens show the same six digits; approve on the
   main device.
3. Servers, groups, keys, trusted server keys, commands and tunnels come over and stay in step:
   changes go out 2 s after you make them, and the phone checks every minute and whenever the app
   comes back.

If Octerm cannot open your local database, it pauses startup and sync to avoid sending accidental
deletions to your other devices. Choose **Try again** to reopen the database.

Lost every device? **Use the recovery key** (on the same screen) signs the phone in again, and can make it the
main device. As on the desktop, only the main device adds devices, removes devices and makes a new
recovery key, and no other device can remove it. Update the worker to v6 from the desktop.

With worker v6, removing another device on the main device asks for your recovery key and
rotates the vault key. **Rotate vault key** also covers devices removed before the upgrade.
Update your other devices and let them sync once before rotating so they can receive the new
key automatically. Older clients can sync until rotation. Afterward, update them and use
**Unlock vault key** with the recovery key if prompted. This keeps local edits and sync history.
If rotation is interrupted or a legacy client removed a device, sync pauses. Run **Rotate vault
key** again on the updated main device. Signing out locally is not a vault rotation.
Previously copied ciphertext remains readable with the previous key. If the recovery key was
also exposed, replace it first and review the device list.

<details>
<summary><b>How it is protected</b></summary>
<br />

- The same protocol and crypto as the desktop's `src/sync`: every item is encrypted on the phone with
  ChaCha20-Poly1305 under the 256-bit vault key, with the item's kind and id bound in. The worker
  stores only ciphertext.
- Pairing is a hybrid exchange: X25519 plus ML-KEM-768 (post-quantum), both fed into HKDF, so the
  vault key stays safe unless both are broken. ML-KEM-768 is FIPS 203 in plain Dart
  (`lib/sync/mlkem.dart`), checked byte for byte against the desktop's `ml-kem` crate. The six-digit
  code is derived from both public parts, so a swapped key shows a different code.
- The device token is replaced every 30 days. The vault key and the token live in a separate file,
  sealed like the data file.
- Item JSON matches the desktop's `serde` output byte for byte, so hashes agree and nothing
  ping-pongs; `test/sync_test.dart` checks the crypto against vectors made with Node's crypto.
</details>

<br />

## Building from source

Needs a stable Flutter (built with 3.47, Dart 3.13 or newer) and the Android SDK.

```powershell
flutter pub get
flutter run                      # on a connected device or emulator
flutter build apk --release      # build\app\outputs\flutter-apk\app-release.apk
flutter test
```

Release builds are signed with the key named in `android/key.properties` (`storeFile`, `storePassword`,
`keyAlias`, `keyPassword`); without that file they fall back to the debug key. Neither the file nor the
keystore is in the repository.

<details>
<summary><b>Screenshots</b></summary>
<br />

The pictures in `docs/screenshots` are drawn by the app itself from demo data, so no real server
ends up in them:

```powershell
flutter test tool/screenshots_test.dart
```

It renders each screen in the dark and the light theme and writes the README images (648 × 1296).
The same run draws store graphics into `fastlane/`, which git ignores. The launcher icons come from
`flutter test tool/brand_icons_test.dart`.
</details>

<br />

## Where data is stored

Everything lives in the app's private folder:

| File | What |
| --- | --- |
| `octerm.db` | Servers, groups, keys, commands, tunnels, trusted keys, history and settings, sealed with ChaCha20-Poly1305 under a random key in the Android Keystore |
| `sync.db` | Sync server, device token and vault key, sealed the same way |
| `home/`, `tmp/` | The local terminal's home folder and its temporary files |

The app lock's settings sit in the Keystore-backed secure storage. Removing the app removes all of
it; with sync on, the servers come back on the next device you restore or pair.

<br />

## Project layout

<details>
<summary><b>Source tree</b></summary>
<br />

| Path | What |
| --- | --- |
| `lib/model.dart` | Data model, field order identical to the desktop's `model.rs` |
| `lib/store.dart` | Encrypted local storage |
| `lib/app_state.dart` | App state: data, sessions, sync, import |
| `lib/ssh/session.dart` | Connecting (jump servers, host keys, auth) and terminal sessions |
| `lib/ssh/keys.dart` | Key import, Ed25519 generation, fingerprints |
| `lib/sync/` | Cloud sync: crypto, ML-KEM-768, worker API, cycle, pairing, recovery |
| `lib/files/fs.dart` | Phone and server file systems, transfers |
| `lib/background.dart`, `android/.../SessionService.kt` | Foreground service that keeps connections alive; Quit |
| `android/.../OctermApplication.kt`, `MainActivity.kt` | The engine lives with the process; the window borrows it, so swiping the app away keeps sessions |
| `lib/local/local_shell.dart` | The local terminal's home folder, start-up file and environment (PTY via `flutter_pty`) |
| `lib/lock.dart`, `lib/ui/lock_screen.dart` | App lock (PIN or fingerprint), lock screen and its settings |
| `lib/ui/` | Screens; `motion.dart` holds the shared animations, `brand.dart` draws the Octerm mark, `osicon.dart` the OS marks |
| `tool/screenshots_test.dart` | README screenshots from demo data |
| `tool/brand_icons_test.dart` | Writes the launcher PNGs from the mark; the adaptive icon is a vector in `android/app/src/main/res/drawable/ic_launcher_foreground.xml` |
| `third_party/xterm` | xterm.dart 4.0.0 (MIT) with one patch: soft-keyboard input is diffed against what was already sent, which stops repeated characters when typing fast |
</details>

<br />

---

<div align="center">
<sub>
<a href="PRIVACY.md">Privacy policy</a> &nbsp;·&nbsp; companion to <a href="https://github.com/mastomii/octerm">Octerm</a> for Windows
<br />
Fonts: <a href="https://github.com/rsms/inter">Inter</a>, Space Grotesk and Cascadia Mono, all SIL Open Font License 1.1 (see <code>assets/fonts/LICENSES.txt</code>).
</sub>
</div>
