import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

enum LockMode { off, pin, biometric }

/// The app lock: a PIN or the phone's fingerprint (one of them) in front of the app. The mobile
/// counterpart of the desktop's app password, kept simple for a phone.
///
/// The data file is already sealed with a key in the Android Keystore; the lock keeps someone
/// holding the unlocked phone out of the app. Its settings and the PIN's hash live in the
/// Keystore-backed secure storage, never in the data file, so neither sync nor an import can
/// change them. Open sessions keep running behind the lock.
class AppLock extends ChangeNotifier with WidgetsBindingObserver {
  static const _name = 'octerm.lock';
  static const pinMin = 4;
  static const pinMax = 8;
  static const iterations = 60000;

  /// Wrong PINs allowed before a wait; the wait doubles after each further miss.
  static const freeTries = 5;

  /// Choices for [after], in seconds.
  static const afterChoices = [0, 60, 300, 900];

  final FlutterSecureStorage _secure;
  final LocalAuthentication _auth;
  AppLock({FlutterSecureStorage? secure, LocalAuthentication? auth})
      : _secure = secure ?? const FlutterSecureStorage(),
        _auth = auth ?? LocalAuthentication();

  LockMode mode = LockMode.off;

  /// Lock when the app comes back after being away this many seconds (0 = at once).
  int after = 60;

  String _salt = '';
  String _hash = '';
  int fails = 0;

  /// Epoch ms until which no PIN is accepted (after too many wrong ones).
  int waitUntil = 0;

  bool locked = false;
  bool loaded = false;
  bool loadFailed = false;
  bool _loading = false;

  /// True while the system's fingerprint prompt is up: it pauses the app, which must not count
  /// as leaving it.
  bool authenticating = false;
  DateTime? _leftAt;

  bool get enabled => mode != LockMode.off;

  Future<void> load() async {
    if (_loading || loaded) return;
    _loading = true;
    try {
      final raw = await _secure.read(key: _name);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        final nextMode = LockMode.values.byName(j['mode'] as String);
        final salt = j['salt'] as String? ?? '';
        final hash = j['hash'] as String? ?? '';
        if (nextMode == LockMode.pin && (base64Decode(salt).length != 16 || base64Decode(hash).length != 32)) {
          throw const FormatException('Invalid PIN settings');
        }
        after = (j['after'] as num?)?.toInt() ?? 60;
        fails = (j['fails'] as num?)?.toInt() ?? 0;
        waitUntil = (j['wait'] as num?)?.toInt() ?? 0;
        _salt = salt;
        _hash = hash;
        mode = nextMode;
      }
    } catch (_) {
      locked = loadFailed = true;
      notifyListeners();
      return;
    } finally {
      _loading = false;
    }
    loadFailed = false;
    locked = enabled;
    loaded = true;
    WidgetsBinding.instance.addObserver(this);
    notifyListeners();
  }

  Future<void> _save() async {
    await _secure.write(
      key: _name,
      value: jsonEncode({'mode': mode.name, 'after': after, 'salt': _salt, 'hash': _hash, 'fails': fails, 'wait': waitUntil}),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!enabled || authenticating) return;
    switch (state) {
      case AppLifecycleState.paused || AppLifecycleState.hidden:
        _leftAt ??= DateTime.now();
      case AppLifecycleState.resumed:
        final left = _leftAt;
        _leftAt = null;
        if (left != null && DateTime.now().difference(left).inSeconds >= after) lockNow();
      default:
    }
  }

  void lockNow() {
    if (!enabled || locked) return;
    locked = true;
    notifyListeners();
  }

  // --- PIN ---------------------------------------------------------------------------------------

  static bool validPin(String pin) => pin.length >= pinMin && pin.length <= pinMax && RegExp(r'^\d+$').hasMatch(pin);

  static Future<String> hashPin(String pin, List<int> salt, {int rounds = iterations}) async {
    final k = await Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: rounds, bits: 256).deriveKeyFromPassword(password: pin, nonce: salt);
    return base64Encode(await k.extractBytes());
  }

  /// Seconds left before another PIN may be tried; 0 when one may.
  int get waitLeft => max(0, ((waitUntil - DateTime.now().millisecondsSinceEpoch) / 1000).ceil());

  Future<bool> _pinMatches(String pin) async {
    if (_hash.isEmpty) return false;
    final h = await hashPin(pin, base64Decode(_salt));
    // Compare without stopping at the first difference.
    var diff = h.length ^ _hash.length;
    for (var i = 0; i < min(h.length, _hash.length); i++) {
      diff |= h.codeUnitAt(i) ^ _hash.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// Checks [pin]; counts misses and starts a wait after [freeTries]. Unlocks on success.
  Future<bool> tryPin(String pin) async {
    if (waitLeft > 0) return false;
    if (await _pinMatches(pin)) {
      fails = 0;
      waitUntil = 0;
      await _save();
      _unlock();
      return true;
    }
    fails++;
    if (fails >= freeTries) {
      final secs = 30 * (1 << min(fails - freeTries, 6)); // 30 s, 1 min, 2 min … up to 32 min
      waitUntil = DateTime.now().millisecondsSinceEpoch + secs * 1000;
    }
    await _save();
    notifyListeners();
    return false;
  }

  /// Checks [pin] without unlocking or counting (for settings changes made while unlocked).
  Future<bool> checkPin(String pin) => _pinMatches(pin);

  Future<void> setPin(String pin) async {
    assert(validPin(pin));
    final rnd = Random.secure();
    final salt = List<int>.generate(16, (_) => rnd.nextInt(256));
    _salt = base64Encode(salt);
    _hash = await hashPin(pin, salt);
    mode = LockMode.pin;
    fails = 0;
    waitUntil = 0;
    await _save();
    notifyListeners();
  }

  // --- fingerprint ---------------------------------------------------------------------------------

  /// The phone has a fingerprint (or face) enrolled, or at least a screen lock to fall back on.
  Future<bool> biometricAvailable() async {
    try {
      return await _auth.isDeviceSupported() && await _auth.canCheckBiometrics && (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Shows the system prompt. The phone's own PIN or pattern is offered as a fallback, so a
  /// failing sensor never locks anyone out of their own app.
  Future<bool> authenticate({String reason = 'Unlock Octerm'}) async {
    if (authenticating) return false;
    authenticating = true;
    notifyListeners();
    try {
      return await _auth.authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
    } catch (e) {
      debugPrint('fingerprint: $e');
      return false;
    } finally {
      // The prompt's own pause/resume arrives just after it closes.
      Future.delayed(const Duration(milliseconds: 600), () {
        authenticating = false;
        _leftAt = null;
        if (hasListeners) notifyListeners();
      });
    }
  }

  Future<bool> unlockWithBiometric() async {
    final ok = await authenticate();
    if (ok) _unlock();
    return ok;
  }

  Future<void> useBiometric() async {
    mode = LockMode.biometric;
    _salt = '';
    _hash = '';
    fails = 0;
    waitUntil = 0;
    await _save();
    notifyListeners();
  }

  // --- general -----------------------------------------------------------------------------------

  Future<void> setAfter(int secs) async {
    after = secs;
    await _save();
    notifyListeners();
  }

  Future<void> turnOff() async {
    mode = LockMode.off;
    _salt = '';
    _hash = '';
    fails = 0;
    waitUntil = 0;
    locked = false;
    await _secure.delete(key: _name);
    notifyListeners();
  }

  void _unlock() {
    locked = false;
    _leftAt = null;
    notifyListeners();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
