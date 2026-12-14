import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps the auth token in the platform secure storage.
class TokenStorage {
  TokenStorage._();

  static final TokenStorage instance = TokenStorage._();

  static const String _key = 'auth.token';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  String? _cache;

  Future<String?> read() async {
    if (_cache != null) return _cache;
    try {
      _cache = await _storage.read(key: _key);
    } catch (_) {
      // Storage unavailable: behave as signed out.
    }
    return _cache;
  }

  Future<void> write(String token) async {
    _cache = token;
    try {
      await _storage.write(key: _key, value: token);
    } catch (_) {}
  }

  Future<void> clear() async {
    _cache = null;
    try {
      await _storage.delete(key: _key);
    } catch (_) {}
  }
}
