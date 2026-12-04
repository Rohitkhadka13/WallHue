import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Single source of truth for the token pair.
class TokenStore {
  TokenStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String accessKey = 'access_token';
  static const String refreshKey = 'refresh_token';

  final FlutterSecureStorage _storage;

  Future<String?> readAccess() => _storage.read(key: accessKey);

  Future<String?> readRefresh() => _storage.read(key: refreshKey);

  Future<void> save({required String access, required String refresh}) async {
    await _storage.write(key: accessKey, value: access);
    await _storage.write(key: refreshKey, value: refresh);
  }

  Future<void> clear() async {
    await _storage.delete(key: accessKey);
    await _storage.delete(key: refreshKey);
  }
}
