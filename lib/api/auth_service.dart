import 'package:darb/api/api_client.dart';
import 'tokon_storag.dart';

class AuthUser {
  const AuthUser({
    required this.fullName,
    required this.email,
    this.phone = '',
  });

  /// Used when the session exists but the profile could not be loaded
  /// (for example, no internet).
  const AuthUser.unknown() : fullName = '', email = '', phone = '';

  final String fullName;
  final String email;
  final String phone;

  // ASSUMPTION: field names of the user object. Adjust here only.
  factory AuthUser.fromJson(Map<String, dynamic> json) {
    String pick(List<String> keys) {
      for (final String key in keys) {
        final Object? value = json[key];
        if (value is String && value.trim().isNotEmpty) return value.trim();
      }
      return '';
    }

    return AuthUser(
      fullName: pick(<String>['full_name', 'fullName', 'name']),
      email: pick(<String>['email']),
      phone: pick(<String>['phone_number', 'phone']),
    );
  }
}

class AuthService {
  AuthService._();

  static final AuthService instance = AuthService._();

  final ApiClient _api = ApiClient.instance;

  // ASSUMPTION: the token key in the login response.
  static String? _tokenOf(Map<String, dynamic> body) {
    String? find(Map<dynamic, dynamic> source) {
      for (final String key in <String>[
        'token',
        'access_token',
        'accessToken',
      ]) {
        final Object? value = source[key];
        if (value is String && value.isNotEmpty) return value;
      }
      return null;
    }

    final String? direct = find(body);
    if (direct != null) return direct;
    final Object? data = body['data'];
    return data is Map ? find(data) : null;
  }

  Future<AuthUser> login({
    required String email,
    required String password,
  }) async {
    // ASSUMPTION: the login body is {email, password}.
    final Map<String, dynamic> body = await _api.post(
      '/api/login',
      body: <String, dynamic>{'email': email, 'password': password},
    );

    final String? token = _tokenOf(body);
    if (token == null) {
      throw const ApiException('Unexpected response from the server.');
    }
    await TokenStorage.instance.write(token);

    final Object? user = body['user'];
    if (user is Map<String, dynamic>) return AuthUser.fromJson(user);
    return me();
  }

  /// Creates the account, then signs in.
  Future<AuthUser> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
  }) async {
    // ASSUMPTION: the register body keys. phone_number is sent as text.
    await _api.post(
      '/api/register',
      body: <String, dynamic>{
        'full_name': fullName,
        'email': email,
        'phone_number': phone,
        'password': password,
      },
    );
    return login(email: email, password: password);
  }

  Future<AuthUser> me() async {
    final Map<String, dynamic> body = await _api.get('/api/me', auth: true);
    final Object? user = body['user'];
    if (user is Map<String, dynamic>) return AuthUser.fromJson(user);
    throw const ApiException('Unexpected response from the server.');
  }

  /// null: no valid session. A user: signed in. When the server cannot be
  /// reached, the session is kept and an empty user is returned.
  Future<AuthUser?> restoreSession() async {
    final String? token = await TokenStorage.instance.read();
    if (token == null || token.isEmpty) return null;

    try {
      return await me();
    } on ApiException catch (e) {
      if (e.unauthorized) return null;
      return const AuthUser.unknown();
    }
  }

  Future<void> logout() => TokenStorage.instance.clear();
}
