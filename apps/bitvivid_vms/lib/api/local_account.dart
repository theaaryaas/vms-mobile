import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/helpers.dart';
import 'package:shared_preferences/shared_preferences.dart';

const localAccountPrefsKey = 'bitvivid.localAccount.v1';
const localAccountMinPasswordLength = 8;
const localAccountAlgo = 'argon2id';
const localAccountVersion = 1;
const localAccountMemoryKib = 19456;
const localAccountIterations = 2;
const localAccountParallelism = 1;
const localAccountHashLength = 32;
const localAccountSaltLength = 16;

class LocalAccountRecord {
  const LocalAccountRecord({
    required this.version,
    required this.user,
    required this.algo,
    required this.saltB64,
    required this.hashB64,
    required this.memoryKib,
    required this.iterations,
    required this.parallelism,
  });

  final int version;
  final String user;
  final String algo;
  final String saltB64;
  final String hashB64;
  final int memoryKib;
  final int iterations;
  final int parallelism;

  Map<String, dynamic> toJson() => {
        'v': version,
        'user': user,
        'algo': algo,
        'salt': saltB64,
        'hash': hashB64,
        'm': memoryKib,
        't': iterations,
        'p': parallelism,
      };

  factory LocalAccountRecord.fromJson(Map<String, dynamic> j) {
    return LocalAccountRecord(
      version: (j['v'] as num?)?.toInt() ?? 0,
      user: (j['user'] ?? '').toString(),
      algo: (j['algo'] ?? '').toString(),
      saltB64: (j['salt'] ?? '').toString(),
      hashB64: (j['hash'] ?? '').toString(),
      memoryKib: (j['m'] as num?)?.toInt() ?? localAccountMemoryKib,
      iterations: (j['t'] as num?)?.toInt() ?? localAccountIterations,
      parallelism: (j['p'] as num?)?.toInt() ?? localAccountParallelism,
    );
  }
}

String normalizeLocalUser(String user) => user.trim().toLowerCase();

bool localAccountMapLooksSafe(Map<String, dynamic> j) {
  if (j.containsKey('password')) return false;
  final blob = jsonEncode(j).toLowerCase();
  return !blob.contains('"password"');
}

Argon2id _argon2({required int memoryKib, required int iterations, required int parallelism}) {
  return Argon2id(
    parallelism: parallelism,
    memory: memoryKib,
    iterations: iterations,
    hashLength: localAccountHashLength,
  );
}

Future<LocalAccountRecord> createLocalAccountRecord({
  required String user,
  required String password,
  List<int>? salt,
}) async {
  final name = user.trim();
  if (name.isEmpty) {
    throw ArgumentError('Username is required');
  }
  if (password.length < localAccountMinPasswordLength) {
    throw ArgumentError('Password must be at least $localAccountMinPasswordLength characters');
  }
  final nonce = salt ?? randomBytes(localAccountSaltLength);
  final algo = _argon2(
    memoryKib: localAccountMemoryKib,
    iterations: localAccountIterations,
    parallelism: localAccountParallelism,
  );
  final key = await algo.deriveKeyFromPassword(password: password, nonce: nonce);
  final hash = await key.extractBytes();
  return LocalAccountRecord(
    version: localAccountVersion,
    user: name,
    algo: localAccountAlgo,
    saltB64: base64Encode(nonce),
    hashB64: base64Encode(hash),
    memoryKib: localAccountMemoryKib,
    iterations: localAccountIterations,
    parallelism: localAccountParallelism,
  );
}

Future<bool> verifyLocalAccount({
  required String user,
  required String password,
  required LocalAccountRecord record,
}) async {
  if (record.algo != localAccountAlgo || record.saltB64.isEmpty || record.hashB64.isEmpty) {
    return false;
  }
  if (normalizeLocalUser(user) != normalizeLocalUser(record.user)) {
    return false;
  }
  try {
    final salt = base64Decode(record.saltB64);
    final expected = base64Decode(record.hashB64);
    final algo = _argon2(
      memoryKib: record.memoryKib,
      iterations: record.iterations,
      parallelism: record.parallelism,
    );
    final key = await algo.deriveKeyFromPassword(password: password, nonce: salt);
    final got = await key.extractBytes();
    if (got.length != expected.length) return false;
    return constantTimeBytesEquality.equals(got, expected);
  } catch (_) {
    return false;
  }
}

class LocalAccountStore {
  Future<LocalAccountRecord?> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(localAccountPrefsKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return null;
      final record = LocalAccountRecord.fromJson(Map<String, dynamic>.from(j));
      if (record.user.isEmpty || record.hashB64.isEmpty) return null;
      return record;
    } catch (_) {
      return null;
    }
  }

  Future<void> save(LocalAccountRecord record) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(localAccountPrefsKey, jsonEncode(record.toJson()));
  }

  Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(localAccountPrefsKey);
  }

  Future<LocalAccountRecord> create({required String user, required String password}) async {
    final record = await createLocalAccountRecord(user: user, password: password);
    await save(record);
    return record;
  }
}
