import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class BankAccountVault {
  Future<void> write(String accountId, String accountNumber);

  Future<String?> read(String accountId);

  Future<void> delete(String accountId);
}

/// Keeps full account identifiers in platform secure storage, outside SQLite.
/// On web, flutter_secure_storage uses its experimental WebCrypto-backed store;
/// the app must run on localhost or a trusted HTTPS origin.
class FlutterSecureBankAccountVault implements BankAccountVault {
  FlutterSecureBankAccountVault([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  String _key(String accountId) => 'wm_app.bank_account.$accountId';

  @override
  Future<void> write(String accountId, String accountNumber) =>
      _storage.write(key: _key(accountId), value: accountNumber);

  @override
  Future<String?> read(String accountId) => _storage.read(key: _key(accountId));

  @override
  Future<void> delete(String accountId) =>
      _storage.delete(key: _key(accountId));
}
