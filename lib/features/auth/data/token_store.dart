import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where the session token is kept between launches.
abstract interface class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();

  /// `admin` for an administrator session, null for a customer one.
  Future<String?> readScope();
  Future<void> writeScope(String? scope);
}

/// Android Keystore / iOS Keychain. The token never goes in plain preferences.
class SecureTokenStore implements TokenStore {
  const SecureTokenStore([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;
  static const _key = 'rp_session_token';
  static const _scopeKey = 'rp_session_scope';

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);

  @override
  Future<void> clear() async {
    await _storage.delete(key: _key);
    await _storage.delete(key: _scopeKey);
  }

  @override
  Future<String?> readScope() => _storage.read(key: _scopeKey);

  @override
  Future<void> writeScope(String? scope) => scope == null
      ? _storage.delete(key: _scopeKey)
      : _storage.write(key: _scopeKey, value: scope);
}

/// For tests.
class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this.token]);

  String? token;
  String? scope;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String token) async => this.token = token;

  @override
  Future<void> clear() async {
    token = null;
    scope = null;
  }

  @override
  Future<String?> readScope() async => scope;

  @override
  Future<void> writeScope(String? scope) async => this.scope = scope;
}
