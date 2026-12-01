import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kafamdakiler/data/services/token_depo.dart';

// K-0019: the access and refresh tokens live in the secure (Keystore-backed) storage and are removed on sign-out.
void main() {
  late FlutterSecureStorage guvenli;
  late GuvenliTokenDepo depo;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    guvenli = const FlutterSecureStorage();
    depo = GuvenliTokenDepo(guvenli);
  });

  test('both tokens are written to the secure storage, and read back from it', () async {
    await depo.kaydet(accessToken: 'a1', refreshToken: 'r1');

    expect(await guvenli.readAll(), {'accessToken': 'a1', 'refreshToken': 'r1'});
    expect(await depo.accessToken(), 'a1');
    expect(await depo.refreshToken(), 'r1');
  });

  test('sign-out clears both tokens from the secure storage', () async {
    await depo.kaydet(accessToken: 'a1', refreshToken: 'r1');
    await depo.temizle();

    expect(await guvenli.readAll(), isEmpty);
    expect(await depo.accessToken(), isNull);
    expect(await depo.refreshToken(), isNull);
  });
}
