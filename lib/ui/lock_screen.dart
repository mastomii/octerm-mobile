import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../lock.dart';
import '../main.dart';
import '../theme.dart';
import 'brand.dart';
import 'dialogs.dart';
import 'motion.dart';
import 'widgets.dart';

/// Makes [AppLock] reachable from widgets; they rebuild when it changes.
class LockScope extends InheritedNotifier<AppLock> {
  const LockScope({super.key, required AppLock lock, required super.child}) : super(notifier: lock);

  static AppLock of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<LockScope>()!.notifier!;
  static AppLock read(BuildContext context) => context.getInheritedWidgetOfExactType<LockScope>()!.notifier!;
}

/// Puts the lock screen over the whole app while locked. The app stays alive underneath (open
/// sessions keep running) but takes no touches and holds no keyboard focus.
class LockGate extends StatelessWidget {
  final Widget child;
  const LockGate({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final lock = LockScope.of(context);
    return Stack(children: [
      ExcludeSemantics(
        excluding: lock.locked,
        child: ExcludeFocus(excluding: lock.locked, child: IgnorePointer(ignoring: lock.locked, child: child)),
      ),
      Positioned.fill(
        child: AnimatedSwitcher(
          duration: Motion.slow,
          switchInCurve: Motion.curve,
          switchOutCurve: Motion.curveIn,
          transitionBuilder: (c, a) => FadeTransition(
            opacity: a,
            child: ScaleTransition(scale: Tween(begin: 1.04, end: 1.0).animate(a), child: c),
          ),
          child: lock.loadFailed
              ? Material(
                  color: Pal.of(context).window,
                  child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Could not read app lock settings.'),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: lock.load, child: const Text('Retry')),
                    ]),
                  ),
                )
              : lock.locked ? const LockScreen(key: ValueKey('locked')) : const SizedBox.shrink(key: ValueKey('open')),
        ),
      ),
    ]);
  }
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  bool forgot = false;
  bool erasing = false;
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lock = LockScope.read(context);
    if (!_asked && lock.mode == LockMode.biometric) {
      _asked = true;
      // Ask for the fingerprint as soon as the lock screen is up.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) lock.unlockWithBiometric();
      });
    }
  }

  Future<void> _erase() async {
    setState(() => erasing = true);
    final s = AppScope.read(context);
    final lock = LockScope.read(context);
    await s.eraseLocal();
    await lock.turnOff();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final lock = LockScope.of(context);
    final body = forgot ? _forgotView(p, lock) : _unlockView(p, lock);
    return Material(
      color: p.window,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: FadeSwap(id: forgot, child: body),
            ),
          ),
        ),
      ),
    );
  }

  Widget _unlockView(Pal p, AppLock lock) {
    final pin = lock.mode == LockMode.pin;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      const Entrance(lift: 16, child: OctermMark(size: 64, alive: true)),
      const SizedBox(height: 16),
      const Text('Octerm is locked', style: TextStyle(fontFamily: 'SpaceGrotesk', fontSize: 22, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      Text(pin ? 'Enter your PIN' : 'Use your fingerprint to unlock', style: TextStyle(color: p.dim)),
      const SizedBox(height: 24),
      if (pin)
        PinPad(onDone: (v) => lock.tryPin(v), waitLeft: () => lock.waitLeft)
      else ...[
        PressScale(
          builder: (context, onHighlight) => InkWell(
            borderRadius: BorderRadius.circular(40),
            onHighlightChanged: onHighlight,
            onTap: lock.authenticating ? null : () => lock.unlockWithBiometric(),
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.accentSoft, border: Border.all(color: p.accent.withValues(alpha: 0.4))),
              child: Icon(Icons.fingerprint_rounded, size: 44, color: p.accent),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextButton(onPressed: lock.authenticating ? null : () => lock.unlockWithBiometric(), child: const Text('Unlock')),
      ],
      const SizedBox(height: 8),
      TextButton(
        onPressed: () => setState(() => forgot = true),
        child: Text(pin ? 'Forgot PIN?' : 'Can\'t unlock?', style: TextStyle(color: p.dim)),
      ),
    ]);
  }

  Widget _forgotView(Pal p, AppLock lock) {
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(child: IconBox(Icons.lock_reset_rounded, color: p.red, size: 56)),
      const SizedBox(height: 16),
      Text(lock.mode == LockMode.pin ? 'Forgot your PIN?' : 'Can\'t unlock?',
          textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'SpaceGrotesk', fontSize: 20, fontWeight: FontWeight.w600)),
      const SizedBox(height: 10),
      Text(
        'The lock cannot be bypassed. You can erase what Octerm keeps on this phone and start '
        'over: servers, keys, commands, the sync login and the local terminal\'s home folder. '
        'This cannot be undone.\n\n'
        'With sync on, join again afterwards to get your servers back. If this phone was the main '
        'device, you need the recovery key for that.',
        style: TextStyle(color: p.dim, height: 1.4),
      ),
      const SizedBox(height: 20),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: p.red, foregroundColor: Colors.white),
        onPressed: erasing ? null : _erase,
        child: erasing ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Erase and start over'),
      ),
      const SizedBox(height: 8),
      TextButton(onPressed: erasing ? null : () => setState(() => forgot = false), child: const Text('Back')),
    ]);
  }
}

/// A PIN entry: dots and a number pad. [onDone] returns true when the PIN is right; a wrong one
/// shakes the dots and clears them.
class PinPad extends StatefulWidget {
  final Future<bool> Function(String pin) onDone;

  /// Seconds before another try is allowed (after too many wrong ones).
  final int Function()? waitLeft;
  final String? error;
  const PinPad({super.key, required this.onDone, this.waitLeft, this.error});

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  String pin = '';
  String? error;
  bool busy = false;
  Timer? _tick;
  late final AnimationController shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  int get wait => widget.waitLeft?.call() ?? 0;

  @override
  void initState() {
    super.initState();
    error = widget.error;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.waitLeft != null) setState(() {});
    });
  }

  @override
  void didUpdateWidget(PinPad old) {
    super.didUpdateWidget(old);
    if (widget.error != old.error) error = widget.error;
  }

  @override
  void dispose() {
    _tick?.cancel();
    shake.dispose();
    super.dispose();
  }

  void _digit(String d) {
    if (busy || wait > 0 || pin.length >= AppLock.pinMax) return;
    HapticFeedback.selectionClick();
    setState(() {
      pin += d;
      error = null;
    });
  }

  void _back() {
    if (busy || pin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => pin = pin.substring(0, pin.length - 1));
  }

  Future<void> _submit() async {
    if (busy || wait > 0) return;
    if (pin.length < AppLock.pinMin) {
      setState(() => error = 'At least ${AppLock.pinMin} digits');
      shake.forward(from: 0);
      return;
    }
    setState(() => busy = true);
    final ok = await widget.onDone(pin);
    if (!mounted) return;
    setState(() {
      busy = false;
      if (!ok) {
        pin = '';
        error = wait > 0 ? null : 'Wrong PIN';
      }
    });
    if (!ok) {
      HapticFeedback.heavyImpact();
      shake.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final w = wait;
    final message = w > 0 ? 'Too many wrong PINs. Try again in ${w >= 60 ? '${(w / 60).ceil()} min' : '$w s'}.' : error;
    Widget key(Widget child, VoidCallback? onTap, {String? label}) => Semantics(
          button: true,
          label: label,
          child: PressScale(
            builder: (context, onHighlight) => InkWell(
              customBorder: const CircleBorder(),
              onHighlightChanged: onHighlight,
              onTap: onTap,
              child: SizedBox(width: 72, height: 72, child: Center(child: child)),
            ),
          ),
        );
    Widget digit(String d) => key(Text(d, style: TextStyle(fontFamily: 'SpaceGrotesk', fontSize: 28, color: p.text)), () => _digit(d), label: d);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      AnimatedBuilder(
        animation: shake,
        builder: (context, child) {
          final t = shake.value;
          return Transform.translate(offset: Offset(math.sin(t * math.pi * 5) * 12 * (1 - t), 0), child: child);
        },
        child: SizedBox(
          height: 22,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < math.max(AppLock.pinMin, pin.length); i++)
              AnimatedContainer(
                duration: Motion.fast,
                curve: Motion.curve,
                margin: const EdgeInsets.symmetric(horizontal: 7),
                width: i < pin.length ? 14 : 12,
                height: i < pin.length ? 14 : 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < pin.length ? (error != null ? p.red : p.accent) : Colors.transparent,
                  border: Border.all(color: i < pin.length ? Colors.transparent : p.borderHi, width: 1.5),
                ),
              ),
          ]),
        ),
      ),
      SizedBox(
        height: 34,
        child: Center(
          child: AnimatedSwitcher(
            duration: Motion.medium,
            child: message == null
                ? const SizedBox.shrink()
                : Text(message, key: ValueKey(message), textAlign: TextAlign.center, style: TextStyle(color: p.red, fontSize: 13)),
          ),
        ),
      ),
      AnimatedOpacity(
        duration: Motion.medium,
        opacity: w > 0 ? 0.35 : 1,
        child: Column(children: [
          for (final row in const [
            ['1', '2', '3'],
            ['4', '5', '6'],
            ['7', '8', '9'],
          ])
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (final d in row) digit(d)]),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            key(Icon(Icons.backspace_outlined, color: p.dim), pin.isEmpty ? null : _back, label: 'Delete'),
            digit('0'),
            key(
              busy
                  ? SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent))
                  : SwapIcon(pin.length >= AppLock.pinMin ? Icons.check_circle_rounded : Icons.check_circle_outline_rounded,
                      color: pin.length >= AppLock.pinMin ? p.accent : p.faint, size: 30),
              _submit,
              label: 'OK',
            ),
          ]),
        ]),
      ),
    ]);
  }
}

/// A full page with a [PinPad]: [check] decides whether a PIN is accepted.
class PinPage extends StatelessWidget {
  final String title;
  final String subtitle;
  final Future<bool> Function(String pin) check;
  const PinPage({super.key, required this.title, required this.subtitle, required this.check});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(subtitle, textAlign: TextAlign.center, style: TextStyle(color: p.dim)),
            const SizedBox(height: 24),
            PinPad(onDone: check),
          ]),
        ),
      ),
    );
  }
}

/// Asks for a new PIN twice; returns it, or null when the user backs out.
class NewPinPage extends StatefulWidget {
  const NewPinPage({super.key});
  @override
  State<NewPinPage> createState() => _NewPinPageState();
}

class _NewPinPageState extends State<NewPinPage> {
  String? first;
  String? error;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(first == null ? 'Choose a PIN' : 'Confirm your PIN')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: FadeSwap(
            id: first == null,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                first == null ? '${AppLock.pinMin} to ${AppLock.pinMax} digits. It cannot be recovered, so pick one you will remember.' : 'Enter the same PIN again.',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.dim),
              ),
              const SizedBox(height: 24),
              PinPad(
                key: ValueKey(first == null),
                error: error,
                onDone: (v) async {
                  if (first == null) {
                    setState(() {
                      first = v;
                      error = null;
                    });
                    return true;
                  }
                  if (v == first) {
                    Navigator.pop(context, v);
                    return true;
                  }
                  setState(() {
                    first = null;
                    error = 'The PINs did not match. Choose it again.';
                  });
                  return true;
                },
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Settings → App lock.
class LockSettingsPage extends StatefulWidget {
  const LockSettingsPage({super.key});
  @override
  State<LockSettingsPage> createState() => _LockSettingsPageState();
}

class _LockSettingsPageState extends State<LockSettingsPage> {
  bool? bio;

  @override
  void initState() {
    super.initState();
    LockScope.read(context).biometricAvailable().then((v) {
      if (mounted) setState(() => bio = v);
    });
  }

  /// Proves it is the owner before the lock is changed: the current PIN or fingerprint.
  Future<bool> _verify() async {
    final lock = LockScope.read(context);
    switch (lock.mode) {
      case LockMode.off:
        return true;
      case LockMode.biometric:
        return lock.authenticate(reason: 'Confirm it\'s you to change the app lock');
      case LockMode.pin:
        final ok = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (ctx) => PinPage(
              title: 'Current PIN',
              subtitle: 'Enter your current PIN to change the app lock.',
              check: (v) async {
                final good = await lock.checkPin(v);
                if (good && ctx.mounted) Navigator.pop(ctx, true);
                return good;
              },
            ),
          ),
        );
        return ok == true;
    }
  }

  Future<void> _choose(LockMode m) async {
    final lock = LockScope.read(context);
    if (m == lock.mode) return;
    switch (m) {
      case LockMode.off:
        if (!await confirm(context, title: 'Turn off the app lock?', body: 'Anyone holding this phone unlocked can open Octerm and your servers.', action: 'Turn off')) return;
        if (!mounted || !await _verify()) return;
        await lock.turnOff();
        if (mounted) toast(context, 'App lock is off');
      case LockMode.pin:
        if (!await _verify() || !mounted) return;
        final pin = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const NewPinPage()));
        if (pin == null) return;
        await lock.setPin(pin);
        if (mounted) toast(context, 'PIN set. Octerm locks with it from now on.');
      case LockMode.biometric:
        if (!await _verify() || !mounted) return;
        if (!await lock.authenticate(reason: 'Confirm your fingerprint to use it for Octerm')) return;
        await lock.useBiometric();
        if (mounted) toast(context, 'Octerm now locks with your fingerprint');
    }
  }

  Future<void> _changePin() async {
    final lock = LockScope.read(context);
    if (!await _verify() || !mounted) return;
    final pin = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const NewPinPage()));
    if (pin == null) return;
    await lock.setPin(pin);
    if (mounted) toast(context, 'PIN changed');
  }

  String _afterText(int s) => switch (s) {
        0 => 'Immediately',
        60 => 'After 1 minute',
        _ => 'After ${s ~/ 60} minutes',
      };

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final lock = LockScope.of(context);
    Widget option(LockMode m, IconData icon, String title, String sub, {bool enabled = true}) => RadioListTile<LockMode>(
          value: m,
          // ignore: deprecated_member_use
          groupValue: lock.mode,
          // ignore: deprecated_member_use
          onChanged: enabled ? (v) => _choose(v!) : null,
          secondary: IconBox(icon, color: m == lock.mode ? p.accent : p.dim, size: 36),
          title: Text(title),
          subtitle: Text(sub, style: TextStyle(color: p.dim, fontSize: 12.5)),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('App lock')),
      body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            'Ask for a PIN or your fingerprint when Octerm opens. Your data is already encrypted on this phone; '
            'the lock keeps out someone holding it unlocked. Open sessions keep running behind it.',
            style: TextStyle(color: p.dim, fontSize: 13, height: 1.35),
          ),
        ),
        const SectionLabel('Lock with'),
        option(LockMode.off, Icons.lock_open_rounded, 'Off', 'Octerm opens without asking'),
        option(LockMode.pin, Icons.pin_rounded, 'PIN', '${AppLock.pinMin} to ${AppLock.pinMax} digits, only for Octerm'),
        option(
          LockMode.biometric,
          Icons.fingerprint_rounded,
          'Fingerprint',
          bio == false ? 'Set up a fingerprint in the phone\'s settings first' : 'With the phone\'s screen lock as a fallback',
          enabled: bio == true || lock.mode == LockMode.biometric,
        ),
        Reveal(
          child: lock.enabled
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const SectionLabel('Lock again'),
                  for (final a in AppLock.afterChoices)
                    RadioListTile<int>(
                      value: a,
                      // ignore: deprecated_member_use
                      groupValue: lock.after,
                      // ignore: deprecated_member_use
                      onChanged: (v) => lock.setAfter(v!),
                      title: Text(_afterText(a)),
                      subtitle: a == 0 ? Text('Every time you leave the app', style: TextStyle(color: p.dim, fontSize: 12.5)) : null,
                    ),
                  const SizedBox(height: 8),
                  if (lock.mode == LockMode.pin)
                    ListTile(leading: const Icon(Icons.password_rounded), title: const Text('Change PIN'), onTap: _changePin),
                  ListTile(
                    leading: const Icon(Icons.lock_rounded),
                    title: const Text('Lock now'),
                    onTap: () {
                      Navigator.popUntil(context, (r) => r.isFirst);
                      lock.lockNow();
                    },
                  ),
                ])
              : null,
        ),
      ]),
    );
  }
}
