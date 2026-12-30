import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octerm_mobile/app_state.dart';
import 'package:octerm_mobile/main.dart' show AppScope;
import 'package:octerm_mobile/model.dart';
import 'package:octerm_mobile/ui/more_page.dart';

class _State extends AppState {
  @override
  void changed() => notifyListeners();
}

Future<void> _paste(WidgetTester t, String json) async {
  await t.tap(find.text('Paste backup JSON'));
  await t.pumpAndSettle();
  await t.enterText(find.byType(TextField), json);
  await t.tap(find.text('Import'));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('backups can contain only trusted fingerprints or only port forwards', (t) async {
    final state = _State();
    await t.pumpWidget(AppScope(state: state, child: const MaterialApp(home: BackupPage())));
    await _paste(t, '{}');
    expect(find.text('No items to import from this backup.'), findsOneWidget);
    await _paste(t, '{"known_hosts":[{"id":"k","host":"host.test","fingerprint":"fp"}]}');
    expect(state.db.knownHosts.single.fingerprint, 'fp');
    await _paste(t, '{"port_forwards":[{"id":"p","host_id":"h","bind_port":1234}]}');
    expect(state.db.portForwards.single.bindPort, 1234);
    expect(state.db.knownHosts.single.id, 'k');
  });

  testWidgets('replacing saved secrets requires a warning and explicit confirmation', (t) async {
    final state = _State();
    state.db.hosts.add(Host(id: 'h', address: 'old', password: 'saved'));
    state.db.groups.add(Group(id: 'g', password: 'saved'));
    state.db.keys.add(SshKey(id: 'k', private: 'saved', passphrase: 'saved'));
    await t.pumpWidget(AppScope(state: state, child: const MaterialApp(home: BackupPage())));
    for (final backup in [
      '{"hosts":[{"id":"h","address":"new","password":""}]}',
      '{"groups":[{"id":"g"}]}',
      '{"keys":[{"id":"k","private":"present"}]}',
      '{"keys":[{"id":"k","passphrase":"present"}]}',
    ]) {
      await _paste(t, backup);
      expect(find.textContaining('will erase saved'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
    }
    expect(state.db.hosts.single.password, 'saved');
    expect(state.db.groups.single.password, 'saved');
    expect(state.db.keys.single.private, 'saved');
    await _paste(t, '{"hosts":[{"id":"h","address":"new"}]}');
    await t.tap(find.text('Replace anyway'));
    await t.pumpAndSettle();
    expect(state.db.hosts.single.address, 'new');
    expect(state.db.hosts.single.password, isEmpty);
    await _paste(t, '{"hosts":[{"id":"h","address":"new"}]}');
    expect(find.textContaining('will erase saved'), findsNothing);
    expect(find.text('Import'), findsOneWidget);
  });
}
