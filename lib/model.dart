// Data model. Field names and their order follow the desktop app's `model.rs`, so the JSON a
// phone writes is byte-for-byte what the desktop would write for the same item. That keeps the
// door open for the desktop's end-to-end-encrypted sync later.

int nowMs() => DateTime.now().millisecondsSinceEpoch;

bool validPort(String value, {bool allowZero = false}) {
  final text = value.trim();
  final port = int.tryParse(text, radix: 10);
  return port != null && port >= (allowZero ? 0 : 1) && port <= 65535;
}

int _seq = 0;
String newId(String prefix) {
  final micros = DateTime.now().microsecondsSinceEpoch;
  _seq = (_seq + 1) & 0xff;
  return '$prefix-${(micros * 1000).toRadixString(16)}${_seq.toRadixString(16).padLeft(2, '0')}';
}

String _s(Object? v) => v is String ? v : '';
String? _os(Object? v) => v is String && v.isNotEmpty ? v : null;
int _i(Object? v, [int d = 0]) => v is int ? v : (v is num ? v.toInt() : d);
bool _b(Object? v) => v == true;

class Group {
  String id;
  String name;
  String? parent;
  String username;
  int port;
  String password;
  String? keyId;
  String? jumpHostId;
  int created;

  Group({required this.id, this.name = '', this.parent, this.username = '', this.port = 0, this.password = '', this.keyId, this.jumpHostId, int? created})
      : created = created ?? nowMs();

  factory Group.fromJson(Map<String, dynamic> j) => Group(
        id: _s(j['id']),
        name: _s(j['name']),
        parent: _os(j['parent']),
        username: _s(j['username']),
        port: _i(j['port']),
        password: _s(j['password']),
        keyId: _os(j['key_id']),
        jumpHostId: _os(j['jump_host_id']),
        created: _i(j['created']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'parent': parent,
        'username': username,
        'port': port,
        'password': password,
        'key_id': keyId,
        'jump_host_id': jumpHostId,
        'created': created,
      };
}

class Host {
  String id;
  String label;
  String address;
  int port;
  String username;
  String? group;
  List<String> tags;
  String password;
  String? keyId;
  String? jumpHostId;
  String startupCommand;
  List<List<String>> env;
  bool agentForwarding;
  int keepalive;
  bool compression;
  String colorScheme;
  String os;
  String notes;
  int lastConnected;
  int created;
  int updated;

  Host({
    required this.id,
    this.label = '',
    this.address = '',
    this.port = 22,
    this.username = '',
    this.group,
    List<String>? tags,
    this.password = '',
    this.keyId,
    this.jumpHostId,
    this.startupCommand = '',
    List<List<String>>? env,
    this.agentForwarding = false,
    this.keepalive = 30,
    this.compression = false,
    this.colorScheme = '',
    this.os = '',
    this.notes = '',
    this.lastConnected = 0,
    this.created = 0,
    this.updated = 0,
  })  : tags = tags ?? [],
        env = env ?? [];

  factory Host.blank() {
    final now = nowMs();
    return Host(id: newId('host'), port: 0, created: now, updated: now);
  }

  factory Host.fromJson(Map<String, dynamic> j) => Host(
        id: _s(j['id']),
        label: _s(j['label']),
        address: _s(j['address']),
        port: j.containsKey('port') ? _i(j['port']) : 22,
        username: _s(j['username']),
        group: _os(j['group']),
        tags: (j['tags'] as List? ?? []).whereType<String>().toList(),
        password: _s(j['password']),
        keyId: _os(j['key_id']),
        jumpHostId: _os(j['jump_host_id']),
        startupCommand: _s(j['startup_command']),
        env: (j['env'] as List? ?? []).whereType<List>().map((p) => p.map((e) => '$e').toList()).where((p) => p.length == 2).toList(),
        agentForwarding: _b(j['agent_forwarding']),
        keepalive: j.containsKey('keepalive') ? _i(j['keepalive']) : 30,
        compression: _b(j['compression']),
        colorScheme: _s(j['color_scheme']),
        os: _s(j['os']),
        notes: _s(j['notes']),
        lastConnected: _i(j['last_connected']),
        created: _i(j['created']),
        updated: _i(j['updated']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'address': address,
        'port': port,
        'username': username,
        'group': group,
        'tags': tags,
        'password': password,
        'key_id': keyId,
        'jump_host_id': jumpHostId,
        'startup_command': startupCommand,
        'env': env,
        'agent_forwarding': agentForwarding,
        'keepalive': keepalive,
        'compression': compression,
        'color_scheme': colorScheme,
        'os': os,
        'notes': notes,
        'last_connected': lastConnected,
        'created': created,
        'updated': updated,
      };

  Host copy() => Host.fromJson(toJson());

  String get displayLabel {
    if (label.trim().isNotEmpty) return label.trim();
    if (username.isNotEmpty) return '$username@$address';
    return address;
  }

  String get endpoint {
    final b = StringBuffer();
    if (username.isNotEmpty) b.write('$username@');
    b.write(address.contains(':') && !address.startsWith('[') && port != 22 && port != 0 ? '[$address]' : address);
    if (port != 22 && port != 0) b.write(':$port');
    return b.toString();
  }
}

class SshKey {
  String id;
  String label;
  String algorithm; // "ED25519" | "ECDSA" | "RSA"
  String private;
  String public;
  String fingerprint;
  String passphrase;
  bool encrypted;
  String comment;
  int created;

  SshKey({
    required this.id,
    this.label = '',
    this.algorithm = '',
    this.private = '',
    this.public = '',
    this.fingerprint = '',
    this.passphrase = '',
    this.encrypted = false,
    this.comment = '',
    int? created,
  }) : created = created ?? nowMs();

  factory SshKey.fromJson(Map<String, dynamic> j) => SshKey(
        id: _s(j['id']),
        label: _s(j['label']),
        algorithm: _s(j['algorithm']),
        private: _s(j['private']),
        public: _s(j['public']),
        fingerprint: _s(j['fingerprint']),
        passphrase: _s(j['passphrase']),
        encrypted: _b(j['encrypted']),
        comment: _s(j['comment']),
        created: _i(j['created']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'algorithm': algorithm,
        'private': private,
        'public': public,
        'fingerprint': fingerprint,
        'passphrase': passphrase,
        'encrypted': encrypted,
        'comment': comment,
        'created': created,
      };
}

class KnownHost {
  String id;
  String host;
  int port;
  String keyType;
  String keyBase64;
  String fingerprint;
  int added;

  KnownHost({required this.id, required this.host, required this.port, required this.keyType, required this.keyBase64, required this.fingerprint, int? added})
      : added = added ?? nowMs();

  factory KnownHost.fromJson(Map<String, dynamic> j) => KnownHost(
        id: _s(j['id']),
        host: _s(j['host']),
        port: _i(j['port'], 22),
        keyType: _s(j['key_type']),
        keyBase64: _s(j['key_base64']),
        fingerprint: _s(j['fingerprint']),
        added: _i(j['added']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'host': host,
        'port': port,
        'key_type': keyType,
        'key_base64': keyBase64,
        'fingerprint': fingerprint,
        'added': added,
      };
}

class Snippet {
  String id;
  String label;
  String script;
  String description;
  int created;
  int updated;

  Snippet({required this.id, this.label = '', this.script = '', this.description = '', int? created, int? updated})
      : created = created ?? nowMs(),
        updated = updated ?? nowMs();

  factory Snippet.fromJson(Map<String, dynamic> j) => Snippet(
        id: _s(j['id']),
        label: _s(j['label']),
        script: _s(j['script']),
        description: _s(j['description']),
        created: _i(j['created']),
        updated: _i(j['updated']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'script': script,
        'description': description,
        'created': created,
        'updated': updated,
      };

  /// `{{name}}` placeholders in order of first use.
  List<String> get variables {
    final out = <String>[];
    for (final m in RegExp(r'\{\{([^}]*)\}\}').allMatches(script)) {
      final name = m.group(1)!.trim();
      if (name.isNotEmpty && !out.contains(name) && !name.contains(RegExp(r'\s'))) out.add(name);
    }
    return out;
  }

  String render(Map<String, String> values) {
    var s = script;
    values.forEach((k, v) => s = s.replaceAll('{{$k}}', v));
    return s;
  }
}

class PortForward {
  String id;
  String label;
  String hostId;
  String pfType; // Local | Remote | Dynamic
  String bindAddress;
  int bindPort;
  String destAddress;
  int destPort;
  bool autoStart;
  String status; // run-time only

  PortForward({
    required this.id,
    this.label = '',
    this.hostId = '',
    this.pfType = 'Local',
    this.bindAddress = '127.0.0.1',
    this.bindPort = 8080,
    this.destAddress = 'localhost',
    this.destPort = 80,
    this.autoStart = false,
    this.status = '',
  });

  factory PortForward.fromJson(Map<String, dynamic> j) => PortForward(
        id: _s(j['id']),
        label: _s(j['label']),
        hostId: _s(j['host_id']),
        pfType: _s(j['pf_type']).isEmpty ? 'Local' : _s(j['pf_type']),
        bindAddress: j.containsKey('bind_address') ? _s(j['bind_address']) : '127.0.0.1',
        bindPort: j.containsKey('bind_port') ? _i(j['bind_port']) : 8080,
        destAddress: j.containsKey('dest_address') ? _s(j['dest_address']) : 'localhost',
        destPort: j.containsKey('dest_port') ? _i(j['dest_port']) : 80,
        autoStart: _b(j['auto_start']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'host_id': hostId,
        'pf_type': pfType,
        'bind_address': bindAddress,
        'bind_port': bindPort,
        'dest_address': destAddress,
        'dest_port': destPort,
        'auto_start': autoStart,
        'status': '',
      };

  String get summary => switch (pfType) {
        'Remote' => 'server $bindAddress:$bindPort → $destAddress:$destPort',
        'Dynamic' => 'SOCKS5 on $bindAddress:$bindPort',
        _ => '$bindAddress:$bindPort → $destAddress:$destPort',
      };
}

class LogEntry {
  String id;
  String hostId;
  String hostLabel;
  String kind;
  int started;
  int ended;
  int bytes;

  LogEntry({required this.id, this.hostId = '', this.hostLabel = '', this.kind = 'ssh', this.started = 0, this.ended = 0, this.bytes = 0});

  factory LogEntry.fromJson(Map<String, dynamic> j) => LogEntry(
        id: _s(j['id']),
        hostId: _s(j['host_id']),
        hostLabel: _s(j['host_label']),
        kind: _s(j['kind']),
        started: _i(j['started']),
        ended: _i(j['ended']),
        bytes: _i(j['bytes']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'host_id': hostId,
        'host_label': hostLabel,
        'kind': kind,
        'started': started,
        'ended': ended,
        'bytes': bytes,
      };
}

/// Phone-side settings. Not part of the desktop's synced data.
class Settings {
  String theme; // dark | light | system
  double fontSize;
  String scheme; // Octerm | Dracula | ...
  bool extraKeys;
  String defaultUsername;
  int defaultPort;
  bool keepScreenOn;
  String sftpLayout; // auto | side | stack

  Settings({this.theme = 'dark', this.fontSize = 13, this.scheme = 'Octerm', this.extraKeys = true, this.defaultUsername = '', this.defaultPort = 22, this.keepScreenOn = false, this.sftpLayout = 'auto'});

  factory Settings.fromJson(Map<String, dynamic> j) => Settings(
        theme: _s(j['theme']).isEmpty ? 'dark' : _s(j['theme']),
        fontSize: (j['font_size'] is num) ? (j['font_size'] as num).toDouble() : 13,
        scheme: _s(j['scheme']).isEmpty ? 'Octerm' : _s(j['scheme']),
        extraKeys: j['extra_keys'] != false,
        defaultUsername: _s(j['default_username']),
        defaultPort: j.containsKey('default_port') ? _i(j['default_port'], 22) : 22,
        keepScreenOn: _b(j['keep_screen_on']),
        sftpLayout: _s(j['sftp_layout']).isEmpty ? 'auto' : _s(j['sftp_layout']),
      );

  Map<String, dynamic> toJson() => {
        'theme': theme,
        'font_size': fontSize,
        'scheme': scheme,
        'extra_keys': extraKeys,
        'default_username': defaultUsername,
        'default_port': defaultPort,
        'keep_screen_on': keepScreenOn,
        'sftp_layout': sftpLayout,
      };
}

class Db {
  int version = 2;
  List<Host> hosts = [];
  List<Group> groups = [];
  List<SshKey> keys = [];
  List<KnownHost> knownHosts = [];
  List<Snippet> snippets = [];
  List<PortForward> portForwards = [];
  List<LogEntry> logs = [];
  Settings settings = Settings();

  Db();

  static List<T> _list<T>(Object? v, T Function(Map<String, dynamic>) f) =>
      (v as List? ?? []).whereType<Map>().map((m) => f(Map<String, dynamic>.from(m))).toList();

  /// Reads the phone's own file, and also an Octerm desktop backup (same top-level shape).
  factory Db.fromJson(Map<String, dynamic> j) {
    final db = Db();
    db.hosts = _list(j['hosts'], Host.fromJson);
    db.groups = _list(j['groups'], Group.fromJson);
    db.keys = _list(j['keys'], SshKey.fromJson);
    db.knownHosts = _list(j['known_hosts'], KnownHost.fromJson);
    db.snippets = _list(j['snippets'], Snippet.fromJson);
    db.portForwards = _list(j['port_forwards'], PortForward.fromJson);
    db.logs = _list(j['logs'], LogEntry.fromJson);
    if (j['mobile_settings'] is Map) db.settings = Settings.fromJson(Map<String, dynamic>.from(j['mobile_settings']));
    return db;
  }

  Map<String, dynamic> toJson() => {
        'version': version,
        'hosts': hosts.map((e) => e.toJson()).toList(),
        'groups': groups.map((e) => e.toJson()).toList(),
        'keys': keys.map((e) => e.toJson()).toList(),
        'known_hosts': knownHosts.map((e) => e.toJson()).toList(),
        'snippets': snippets.map((e) => e.toJson()).toList(),
        'port_forwards': portForwards.map((e) => e.toJson()).toList(),
        'logs': logs.map((e) => e.toJson()).toList(),
        'mobile_settings': settings.toJson(),
      };

  Host? host(String? id) => id == null ? null : hosts.where((h) => h.id == id).firstOrNull;
  Group? group(String? id) => id == null ? null : groups.where((g) => g.id == id).firstOrNull;
  SshKey? key(String? id) => id == null ? null : keys.where((k) => k.id == id).firstOrNull;

  /// The group chain from `id` up to the root (nearest first). Cycles are cut.
  List<Group> groupChain(String? id) {
    final out = <Group>[];
    var cur = id;
    while (true) {
      final g = group(cur);
      if (g == null || out.any((x) => x.id == g.id) || out.length > 16) break;
      out.add(g);
      cur = g.parent;
    }
    return out;
  }

  String groupPath(String? id) => groupChain(id).reversed.map((g) => g.name).join(' / ');

  /// Host settings with empty fields filled from its groups and the defaults.
  Host effective(Host h) {
    final e = h.copy();
    for (final g in groupChain(h.group)) {
      if (e.username.isEmpty && g.username.isNotEmpty) e.username = g.username;
      if (e.password.isEmpty && g.password.isNotEmpty) e.password = g.password;
      if (e.keyId == null && g.keyId != null) e.keyId = g.keyId;
      if (e.jumpHostId == null && g.jumpHostId != null) e.jumpHostId = g.jumpHostId;
      if (e.port == 0 && g.port != 0) e.port = g.port;
    }
    if (e.username.isEmpty) e.username = settings.defaultUsername;
    if (e.port == 0) e.port = settings.defaultPort < 1 ? 22 : settings.defaultPort;
    return e;
  }

  int hostsInTree(String groupId) => hosts.where((h) => groupChain(h.group).any((g) => g.id == groupId)).length;
}
