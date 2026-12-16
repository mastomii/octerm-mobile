import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/ui/brand.dart';
import 'package:octerm_mobile/ui/motion.dart';
import 'package:octerm_mobile/ui/widgets.dart';

void main() {
  testWidgets('animated icons work without a colour of their own (navigation bar, toggles)', (t) async {
    var tab = 0;
    late StateSetter set;
    await t.pumpWidget(MaterialApp(
      home: StatefulBuilder(builder: (context, s) {
        set = s;
        Widget icon(int i, IconData off, IconData on) => SwapIcon(tab == i ? on : off);
        return Scaffold(
          body: Column(children: [
            IconButton(onPressed: () {}, icon: SwapIcon(tab == 0 ? Icons.visibility_rounded : Icons.visibility_off_rounded)),
            const Entrance(index: 3, child: Text('row')),
            const PopIn(child: Text('chip')),
            Reveal(child: tab == 1 ? const Text('bar') : null),
            const Dot(Colors.green, pulse: true),
            const OctermMark(size: 40, alive: true),
          ]),
          bottomNavigationBar: NavigationBar(selectedIndex: tab, destinations: [
            NavigationDestination(icon: icon(0, Icons.dns_outlined, Icons.dns_rounded), selectedIcon: icon(0, Icons.dns_outlined, Icons.dns_rounded), label: 'A'),
            NavigationDestination(icon: icon(1, Icons.code_outlined, Icons.data_object_rounded), selectedIcon: icon(1, Icons.code_outlined, Icons.data_object_rounded), label: 'B'),
          ]),
        );
      }),
    ));
    await t.pump(const Duration(milliseconds: 400));
    set(() => tab = 1);
    await t.pump(const Duration(milliseconds: 100)); // mid-swap: old and new icon both on screen
    expect(find.byIcon(Icons.data_object_rounded), findsOneWidget);
    await t.pump(const Duration(milliseconds: 400));
    expect(t.takeException(), isNull);
    expect(find.text('bar'), findsOneWidget);
    expect(find.byIcon(Icons.code_outlined), findsNothing);
  });

  testWidgets('dialogs open through the scaling route', (t) async {
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    })));
    final r = showAppDialog<bool>(context: ctx, builder: (c) => AlertDialog(title: const Text('Sure?'), actions: [TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Yes'))]));
    await t.pumpAndSettle();
    await t.tap(find.text('Yes'));
    await t.pumpAndSettle();
    expect(await r, isTrue);
  });
}
