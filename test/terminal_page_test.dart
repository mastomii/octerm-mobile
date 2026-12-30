import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/app_state.dart';
import 'package:octerm_mobile/main.dart' show AppScope;
import 'package:octerm_mobile/ssh/session.dart';
import 'package:octerm_mobile/ui/terminal_page.dart';
import 'package:xterm/xterm.dart';

void main() {
  testWidgets('selection stays with its terminal when switching tabs or closing the active session', (t) async {
    t.binding.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );
    final first = TermSession.local()..host.label = 'First';
    final second = TermSession.local()..host.label = 'Second';
    final state = AppState()..sessions.addAll([first, second]);
    await t.pumpWidget(AppScope(state: state, child: MaterialApp(home: TerminalPage(initial: first))));
    await t.pump();
    TerminalView view() => t.widget<TerminalView>(find.byType(TerminalView));
    void select(TermSession session) {
      final buffer = session.terminal.buffer;
      view().controller!.setSelection(buffer.createAnchor(0, 0), buffer.createAnchor(3, 0));
      expect(view().controller!.selection, isNotNull);
    }

    select(first);
    await t.tap(find.text('Second'));
    await t.pump();
    expect(view().terminal, second.terminal);
    expect(view().controller!.selection, isNull);

    select(second);
    state.sessions.remove(second);
    state.notifyListeners();
    await t.pump();
    expect(view().terminal, first.terminal);
    expect(view().controller!.selection, isNull);
    await t.pumpWidget(const SizedBox());
    first.dispose();
    second.dispose();
    state.dispose();
  });
}
