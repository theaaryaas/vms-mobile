import 'package:bitvivid_vms/api/local_account.dart';
import 'package:bitvivid_vms/api/site_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('create stores Argon2id blob without a password field', () async {
    final rec = await createLocalAccountRecord(user: 'Operator', password: 'correct-horse');
    expect(rec.user, 'Operator');
    expect(rec.algo, localAccountAlgo);
    expect(rec.hashB64, isNotEmpty);
    expect(rec.saltB64, isNotEmpty);
    expect(localAccountMapLooksSafe(rec.toJson()), isTrue);
    expect(jsonHasPasswordKey(rec.toJson()), isFalse);
  });

  test('verify accepts the right password and rejects the wrong one', () async {
    final rec = await createLocalAccountRecord(user: 'ops', password: 'twelvechars!');
    expect(await verifyLocalAccount(user: 'OPS', password: 'twelvechars!', record: rec), isTrue);
    expect(await verifyLocalAccount(user: 'ops', password: 'wrong-password', record: rec), isFalse);
    expect(await verifyLocalAccount(user: 'other', password: 'twelvechars!', record: rec), isFalse);
  });

  test('reset wipes local account prefs and site secrets', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LocalAccountStore();
    await store.create(user: 'ops', password: 'twelvechars!');
    expect(await store.load(), isNotNull);

    final sites = SiteStore();
    sites.sites = [
      SavedSite(
        id: '1',
        name: 'Plant',
        api: 'https://vms.example/api',
        keycloak: '',
        realm: '',
        clientId: 'vmsfe',
        user: 'admin',
        password: 'secret',
        accessToken: 'at',
        refreshToken: 'rt',
        secret: 'sec',
        expiresAtMs: 99,
      ),
    ];
    sites.wipeSecrets();
    expect(sites.sites.single.password, isEmpty);
    expect(sites.sites.single.accessToken, isEmpty);
    expect(sites.sites.single.refreshToken, isEmpty);
    expect(sites.sites.single.secret, isEmpty);
    expect(sites.sites.single.user, 'admin');
    expect(sites.sites.single.api, contains('vms.example'));

    await store.clear();
    expect(await store.load(), isNull);
  });
}

bool jsonHasPasswordKey(Map<String, dynamic> j) => j.keys.any((k) => k.toLowerCase() == 'password');
