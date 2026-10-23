import 'package:admin_mobile/data/remembered_login_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'persists and reads email and password only in secure storage',
    () async {
      final store = RememberedLoginStore(const FlutterSecureStorage());
      expect(await store.read(), isNull);

      await store.save(email: 'admin@example.com', password: 'segredo');
      final restored = await RememberedLoginStore(
        const FlutterSecureStorage(),
      ).read();
      expect(restored?.email, 'admin@example.com');
      expect(restored?.password, 'segredo');
    },
  );

  test('clears both values when remembering is disabled', () async {
    final store = RememberedLoginStore(const FlutterSecureStorage());
    await store.save(email: 'admin@example.com', password: 'segredo');
    await store.clear();
    expect(await store.read(), isNull);
    expect(
      await const FlutterSecureStorage().read(key: 'admin_login_email'),
      isNull,
    );
    expect(
      await const FlutterSecureStorage().read(key: 'admin_login_password'),
      isNull,
    );
  });
}
