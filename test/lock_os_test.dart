import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:octerm_mobile/lock.dart';
import 'package:octerm_mobile/model.dart';
import 'package:octerm_mobile/ui/lock_screen.dart';
import 'package:octerm_mobile/ui/osicon.dart';
import 'package:octerm_mobile/ui/widgets.dart';

class _RetryAuth implements LocalAuthentication {
  int prompts = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #authenticate) return Future.value(++prompts == 2);
    return super.noSuchMethod(invocation);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('OS marks', () {
    test('os-release IDs map to the desktop\'s families', () {
      expect(OsIcon.family('ubuntu'), 'ubuntu');
      expect(OsIcon.family('linuxmint'), 'ubuntu');
      expect(OsIcon.family('rocky'), 'rhel');
      expect(OsIcon.family('almalinux'), 'rhel');
      expect(OsIcon.family('opensuse-leap'), 'suse');
      expect(OsIcon.family('Darwin'), 'macos');
      expect(OsIcon.family('freebsd'), 'bsd');
      expect(OsIcon.family('plan9'), isNull);
      expect(OsIcon.family(''), isNull);
      for (final f in OsIcon.families) {
        expect(OsIcon.name(f), isNotEmpty, reason: f);
      }
    });

    testWidgets('every mark paints, and a server shows its mark once its OS is known', (t) async {
      final h = Host(id: 'h1', label: 'web server', address: '10.0.0.1');
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Wrap(children: [
            for (final f in OsIcon.families) OsMark(f, size: 24, bg: Colors.black),
            HostAvatar(h),
            const OsPill('debian'),
          ]),
        ),
      ));
      expect(find.text('WS'), findsOneWidget, reason: 'initials before the OS is known');
      expect(find.text('Debian'), findsOneWidget);
      h.os = 'ubuntu';
      await t.pumpWidget(MaterialApp(home: Scaffold(body: HostAvatar(h))));
      await t.pumpAndSettle();
      expect(find.text('WS'), findsNothing);
      expect(find.byWidgetPredicate((w) => w is OsMark && w.family == 'ubuntu'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('app lock', () {
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

    test('a PIN locks, unlocks, and waits after too many wrong ones', () async {
      final lock = AppLock();
      await lock.load();
      expect(lock.enabled, isFalse);
      expect(lock.locked, isFalse);
      expect(AppLock.validPin('123'), isFalse);
      expect(AppLock.validPin('12a4'), isFalse);
      expect(AppLock.validPin('123456789'), isFalse);
      expect(AppLock.validPin('2468'), isTrue);

      await lock.setPin('2468');
      expect(lock.mode, LockMode.pin);

      // A fresh start reads it back and opens locked.
      final again = AppLock();
      await again.load();
      expect(again.mode, LockMode.pin);
      expect(again.locked, isTrue);
      expect(await again.tryPin('0000'), isFalse);
      expect(again.locked, isTrue);
      expect(await again.tryPin('2468'), isTrue);
      expect(again.locked, isFalse);
      expect(again.fails, 0);

      again.lockNow();
      for (var i = 0; i < AppLock.freeTries; i++) {
        expect(await again.tryPin('1111'), isFalse);
      }
      expect(again.waitLeft, greaterThan(0));
      // Even the right PIN waits.
      expect(await again.tryPin('2468'), isFalse);
      expect(again.locked, isTrue);

      await again.turnOff();
      final off = AppLock();
      await off.load();
      expect(off.enabled, isFalse);
      expect(off.locked, isFalse);
    });

    testWidgets('unreadable lock settings keep the app private until retry succeeds', (t) async {
      final lock = AppLock();
      for (final raw in ['{', '{"mode":"unknown"}', '{"mode":"pin"}']) {
        FlutterSecureStorage.setMockInitialValues({'octerm.lock': raw});
        await lock.load();
        expect(lock.loaded, isFalse);
        expect(lock.locked, isTrue);
      }
      await t.pumpWidget(MaterialApp(
        builder: (context, child) => LockScope(lock: lock, child: LockGate(child: child!)),
        home: const Scaffold(body: Text('private content')),
      ));
      expect(find.bySemanticsLabel('private content'), findsNothing);
      FlutterSecureStorage.setMockInitialValues({});
      await t.tap(find.text('Retry'));
      await t.pumpAndSettle();
      expect(lock.loaded, isTrue);
      expect(lock.locked, isFalse);
      expect(find.bySemanticsLabel('private content'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      lock.dispose();
    });

    testWidgets('biometric unlock can be retried after cancelling the first prompt', (t) async {
      final auth = _RetryAuth();
      final lock = AppLock(auth: auth)
        ..mode = LockMode.biometric
        ..locked = true;
      await t.pumpWidget(MaterialApp(
        builder: (context, child) => LockScope(lock: lock, child: LockGate(child: child!)),
        home: const Scaffold(),
      ));
      await t.pump();
      expect(t.widget<TextButton>(find.widgetWithText(TextButton, 'Unlock')).onPressed, isNull);
      await t.pump(const Duration(milliseconds: 601));
      expect(lock.locked, isTrue);
      await t.tap(find.text('Unlock'));
      await t.pump();
      expect(auth.prompts, 2);
      expect(lock.locked, isFalse);
      await t.pump(const Duration(milliseconds: 601));
      await t.pumpWidget(const SizedBox());
      lock.dispose();
    });

    testWidgets('the lock screen covers the app and takes its touches', (t) async {
      final lock = AppLock();
      await t.runAsync(() async {
        await lock.load();
        await lock.setPin('1357');
      });
      lock.lockNow();
      var tapped = 0;
      await t.pumpWidget(MaterialApp(
        builder: (context, child) => LockScope(lock: lock, child: LockGate(child: child!)),
        home: Scaffold(body: Center(child: ElevatedButton(onPressed: () => tapped++, child: const Text('behind')))),
      ));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Octerm is locked'), findsOneWidget);
      await t.tap(find.text('behind'), warnIfMissed: false);
      expect(tapped, 0, reason: 'the app behind takes no touches while locked');
      await t.pumpWidget(const SizedBox());
    });
  });
}
