import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_state.dart';
import 'background.dart';
import 'lock.dart';
import 'theme.dart';
import 'version.dart';
import 'ui/dialogs.dart';
import 'ui/home.dart';
import 'ui/lock_screen.dart';
import 'ui/brand.dart';
import 'ui/motion.dart';
import 'ui/widgets.dart';

final navigatorKey = GlobalKey<NavigatorState>();

/// True while the splash must stay up even if the app has loaded, so its name and version can be read.
/// main() lets go of it after a while; tools that build [OctermApp] themselves set it to false.
final holdSplash = ValueNotifier(true);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Read the lock first, so nothing of the app shows before it.
  final lock = AppLock();
  await lock.load();
  final state = AppState();
  state.ui = DialogSessionUi(navigatorKey);
  state.onNotice = (text) {
    final c = navigatorKey.currentContext;
    if (c != null) toast(c, text);
  };
  state.load();
  Background.onQuit(state.quit);
  runApp(OctermApp(state: state, lock: lock));
  Future.delayed(const Duration(milliseconds: 3500), () => holdSplash.value = false);
}

/// Makes [AppState] reachable from any widget; widgets that read it rebuild on change.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

class OctermApp extends StatelessWidget {
  final AppState state;
  final AppLock lock;
  const OctermApp({super.key, required this.state, required this.lock});

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: LockScope(
        lock: lock,
        child: Builder(
          builder: (context) {
            final s = AppScope.of(context);
            return MaterialApp(
              title: 'Octerm',
              debugShowCheckedModeBanner: false,
              navigatorKey: navigatorKey,
              theme: buildTheme(Brightness.light),
              darkTheme: buildTheme(Brightness.dark),
              themeMode: s.themeMode,
              builder: (context, child) {
                final dark = Theme.of(context).brightness == Brightness.dark;
                final p = Pal.of(context);
                return AnnotatedRegion<SystemUiOverlayStyle>(
                  value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: p.window),
                  child: LockGate(child: child!),
                );
              },
              home: s.loadFailed
                  ? Scaffold(
                      body: SafeArea(
                        child: EmptyState(
                          icon: Icons.error_outline_rounded,
                          title: 'Could not open local data',
                          action: OutlinedButton(onPressed: s.load, child: const Text('Try again')),
                        ),
                      ),
                    )
                  : ValueListenableBuilder(
                      valueListenable: holdSplash,
                      builder: (_, hold, _) => FadeSwap(id: s.loaded && !hold, alignment: Alignment.center, child: s.loaded && !hold ? const HomeShell() : const _Splash()),
                    ),
            );
          },
        ),
      ),
    );
  }
}

/// Takes over from Android's splash: the mark stays where Android drew it (ic_splash puts it 96 dp
/// wide in the middle), then the name and version rise in below it, clear of the mark.
class _Splash extends StatelessWidget {
  const _Splash();
  static const mark = 96.0;
  static const gap = 40.0;

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Scaffold(
      backgroundColor: p.window,
      body: LayoutBuilder(
        builder: (context, c) => Stack(
          children: [
            const Center(child: OctermMark(size: mark, alive: true)),
            Positioned(
              left: 0,
              right: 0,
              top: c.maxHeight / 2 + mark / 2 + gap,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Entrance(
                    lift: 10,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'Oc',
                            style: TextStyle(color: p.text),
                          ),
                          TextSpan(
                            text: 'term',
                            style: TextStyle(color: Theme.of(context).brightness == Brightness.dark ? Brand.mint : Brand.mintDeep),
                          ),
                        ],
                      ),
                      style: const TextStyle(fontFamily: 'SpaceGrotesk', fontWeight: FontWeight.w600, fontSize: 32, letterSpacing: -0.4),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Entrance(
                    index: 3,
                    lift: 10,
                    child: Text(
                      'v$appVersion',
                      style: TextStyle(fontFamily: 'CascadiaMono', fontSize: 13, color: p.faint),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
