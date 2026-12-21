import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class SavedSite {
  SavedSite({
    required this.id,
    required this.name,
    required this.api,
    required this.keycloak,
    required this.realm,
    required this.clientId,
    this.secret = '',
    required this.user,
    this.password = '',
    this.accessToken = '',
    this.refreshToken = '',
    this.expiresAtMs = 0,
  });

  String id;
  String name;
  String api;
  String keycloak;
  String realm;
  String clientId;
  String secret;
  String user;
  String password;
  String accessToken;
  String refreshToken;
  int expiresAtMs;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'api': api,
        'keycloak': keycloak,
        'realm': realm,
        'clientId': clientId,
        'secret': secret,
        'user': user,
        'password': password,
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'expiresAtMs': expiresAtMs,
      };

  factory SavedSite.fromJson(Map<String, dynamic> j) => SavedSite(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? 'Site').toString(),
        api: (j['api'] ?? '').toString(),
        keycloak: (j['keycloak'] ?? '').toString(),
        realm: (j['realm'] ?? '').toString(),
        clientId: (j['clientId'] ?? j['client'] ?? 'vmsfe').toString(),
        secret: (j['secret'] ?? '').toString(),
        user: (j['user'] ?? '').toString(),
        password: (j['password'] ?? '').toString(),
        accessToken: (j['accessToken'] ?? '').toString(),
        refreshToken: (j['refreshToken'] ?? '').toString(),
        expiresAtMs: (j['expiresAtMs'] as num?)?.toInt() ?? 0,
      );

  String get key => '${normalizeApi(api)}|${user.trim().toLowerCase()}';

  static String normalizeApi(String api) {
    var s = api.trim().replaceAll(RegExp(r'/+$'), '');
    try {
      final u = Uri.parse(s);
      if (u.hasScheme && u.host.isNotEmpty) {
        final path = u.path.replaceAll(RegExp(r'/+$'), '');
        return '${u.scheme.toLowerCase()}://${u.host.toLowerCase()}${u.hasPort ? ':${u.port}' : ''}$path';
      }
    } catch (_) {}
    return s.toLowerCase();
  }
}

class SiteStore {
  static const _sitesKey = 'bitvivid.sites.v1';
  static const _lastKey = 'bitvivid.sites.lastId';

  List<SavedSite> sites = [];
  String? lastId;
  bool lastUpsertWasInsert = false;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    lastId = p.getString(_lastKey);
    final raw = p.getString(_sitesKey);
    if (raw == null || raw.isEmpty) {
      sites = [];
      return;
    }
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      sites = list
          .whereType<Map>()
          .map((e) => SavedSite.fromJson(Map<String, dynamic>.from(e)))
          .where((s) => s.api.isNotEmpty)
          .toList();
    } catch (_) {
      sites = [];
    }
  }

  Future<void> persist() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_sitesKey, jsonEncode(sites.map((s) => s.toJson()).toList()));
    if (lastId != null) {
      await p.setString(_lastKey, lastId!);
    }
  }

  SavedSite upsert(SavedSite incoming) {
    incoming.api = SavedSite.normalizeApi(incoming.api);
    incoming.user = incoming.user.trim();
    if (incoming.id.isEmpty) {
      incoming.id = DateTime.now().millisecondsSinceEpoch.toString();
    }
    final idx = sites.indexWhere((s) => s.id == incoming.id || s.key == incoming.key);
    if (idx >= 0) {
      lastUpsertWasInsert = false;
      if (incoming.password.isEmpty) incoming.password = sites[idx].password;
      if (incoming.refreshToken.isEmpty) incoming.refreshToken = sites[idx].refreshToken;
      if (incoming.accessToken.isEmpty) incoming.accessToken = sites[idx].accessToken;
      if (incoming.keycloak.isEmpty) incoming.keycloak = sites[idx].keycloak;
      if (incoming.realm.isEmpty) incoming.realm = sites[idx].realm;
      if (incoming.clientId.isEmpty) incoming.clientId = sites[idx].clientId;
      incoming.id = sites[idx].id;
      sites[idx] = incoming;
    } else {
      lastUpsertWasInsert = true;
      sites.add(incoming);
    }
    lastId = incoming.id;
    return incoming;
  }

  Future<void> remove(String id) async {
    sites.removeWhere((s) => s.id == id);
    if (lastId == id) lastId = sites.isEmpty ? null : sites.first.id;
    await persist();
  }

  /// Drops stored VMS secrets so a local-account reset cannot unlock saved sites.
  void wipeSecrets() {
    for (final s in sites) {
      s.password = '';
      s.accessToken = '';
      s.refreshToken = '';
      s.secret = '';
      s.expiresAtMs = 0;
    }
  }

  SavedSite? get last {
    if (sites.isEmpty) return null;
    for (final s in sites) {
      if (s.id == lastId) return s;
    }
    return sites.first;
  }
}
