// Run by the desktop's opt-in cross-client integration test against its isolated Worker.
import 'dart:convert';
import 'dart:io';
import 'package:octerm_mobile/sync/crypto.dart';
import 'package:octerm_mobile/sync/sync.dart';

Future<void> main() async {
  final input = jsonDecode(await stdin.transform(utf8.decoder).join()) as Map;
  final url = input['url'] as String;
  if (Uri.parse(url).host != '127.0.0.1') throw StateError('Local fixture only');
  final words = input['words'] as String;
  final st = input['state'] == null
      ? await recoverSync(url, words, 'Android')
      : SyncState.fromJson(Map<String, dynamic>.from(input['state']))!;
  if (st.url != url) throw StateError('Unexpected server');
  await st.refreshVault(() async => stdout.writeln(jsonEncode(st.toJson())));
  if (input['state'] != null) {
    final page = await st.worker.get('/v1/items');
    final row = (page['items'] as List).single;
    final plain = await SyncCrypto.open(st.key, 'access/1', row['blob']);
    if (utf8.decode(plain) != 'desktop log') throw StateError('Wrong access record');
    await makeMain(st.worker, words, st.deviceId);
    await st.rotateVault(words, input['target']);
  }
  stdout.writeln(jsonEncode(st.toJson()));
}
