import '../services/lan_sync.dart';

import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../services/api_client.dart';

class AuthUser {
  final int id;
  final String username;
  final String email;
  final String firstName;
  final String lastName;
  final String image;
  final String role;

  const AuthUser({
    required this.id,
    required this.username,
    required this.email,
    required this.firstName,
    required this.lastName,
    required this.image,
    required this.role,
  });

  String get fullName {
    final name = '$firstName $lastName'.trim();
    return name.isEmpty ? username : name;
  }

  factory AuthUser.fromJson(Map<String, dynamic> json) => AuthUser(
    id: (json['id'] as num?)?.toInt() ?? 0,
    username: (json['username'] as String?) ?? '',
    email: (json['email'] as String?) ?? '',
    firstName: (json['firstName'] as String?) ?? '',
    lastName: (json['lastName'] as String?) ?? '',
    image: (json['image'] as String?) ?? '',
    role: json['role'] == 'Student'
        ? 'Customer'
        : (json['role'] as String?) ?? 'Customer',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'email': email,
    'firstName': firstName,
    'lastName': lastName,
    'image': image,
    'role': role,
  };
}

/// Auth against the DummyJSON API + persistent session in encrypted storage
/// (iOS Keychain / Android KeyStore).
///
/// - Login:    POST /auth/login   -> accessToken + refreshToken
/// - Restore:  GET  /auth/me      (Bearer token), then POST /auth/refresh
/// - Register: POST /users/add    (DummyJSON only SIMULATES creating users,
///             so the account is also kept locally to be able to log in)
class AuthManager extends ChangeNotifier {
  AuthManager() : _forceLanDemo = false;

  @visibleForTesting
  AuthManager.lanDemo() : _forceLanDemo = true;

  final bool _forceLanDemo;

  static const _storage = FlutterSecureStorage();
  static const _kAccess = 'access_token';
  static const _kRefresh = 'refresh_token';
  static const _kUser = 'auth_user';
  static const _kLocalAccounts = 'local_accounts';

  // Private-network HTTP is a local demo and does not use remote sessions.
  bool get _lanDemo =>
      _forceLanDemo ||
      (kIsWeb &&
          Uri.base.scheme == 'http' &&
          !{'localhost', '127.0.0.1', '::1'}.contains(Uri.base.host));

  Future<String?> _read(String key) async {
    if (!_lanDemo) return _storage.read(key: key);
    return (await SharedPreferences.getInstance()).getString('lan_demo:$key');
  }

  Future<void> _write(String key, String value) async {
    if (!_lanDemo) {
      await _storage.write(key: key, value: value);
      return;
    }
    if (!await (await SharedPreferences.getInstance()).setString(
      'lan_demo:$key',
      value,
    )) {
      throw const ApiException('Не удалось сохранить данные в браузере.');
    }
  }

  Future<void> _delete(String key) async {
    if (!_lanDemo) {
      await _storage.delete(key: key);
      return;
    }
    await (await SharedPreferences.getInstance()).remove('lan_demo:$key');
  }

  String _passwordHash(String password, String salt) =>
      sha256.convert(utf8.encode('$salt:$password')).toString();

  AuthUser? _user;
  String? _accessToken;
  String? _refreshToken;

  AuthUser? get user => _user;
  bool get isLoggedIn => _user != null;
  String? get accessToken => _accessToken;

  // ---------- session restore (call once before runApp) ----------

  Future<void> restoreSession() async {
    try {
      final access = await _read(_kAccess);
      final rawUser = await _read(_kUser);
      if (access == null || rawUser == null) return;

      _accessToken = access;
      _refreshToken = await _read(_kRefresh);
      _user = AuthUser.fromJson(jsonDecode(rawUser) as Map<String, dynamic>);

      if (lanSyncEnabled || access.startsWith('local-')) {
        return; // locally registered account
      }
      await _validateWithServer();
    } catch (e) {
      debugPrint('Session restore failed: $e');
      await _clearSession();
    }
  }

  Future<void> _validateWithServer() async {
    try {
      final me = await requestJson(
        'GET',
        apiUri('/auth/me'),
        token: _accessToken,
      );
      _user = AuthUser.fromJson(me as Map<String, dynamic>);
      await _write(_kUser, jsonEncode(_user!.toJson()));
    } on ApiException catch (e) {
      if (e.isAuthError) {
        // Access token expired -> try the refresh token
        final stillValid = await _refreshTokens();
        if (!stillValid) await _clearSession();
      }
      // Offline / server down: keep the cached session (offline-first).
    }
  }

  /// Returns false when the session is definitely dead.
  Future<bool> _refreshTokens() async {
    final refreshToken = _refreshToken;
    if (refreshToken == null) return false;
    try {
      final data = await requestJson(
        'POST',
        apiUri('/auth/refresh'),
        body: {'refreshToken': refreshToken, 'expiresInMins': 60},
      ) as Map<String, dynamic>;
      _accessToken = data['accessToken'] as String;
      _refreshToken = (data['refreshToken'] as String?) ?? refreshToken;
      await _write(_kAccess, _accessToken!);
      await _write(_kRefresh, _refreshToken ?? refreshToken);
      return true;
    } on ApiException catch (e) {
      return !(e.isAuthError || e.statusCode == 400);
    }
  }

  // ---------- login / register / logout ----------

  Future<void> login(String username, String password) async {
    if (lanSyncEnabled) {
      final result = await lanRequest(
        'login',
        data: {'username': username, 'password': password},
      );
      await _startSession(
        AuthUser.fromJson(result['user'] as Map<String, dynamic>),
        result['token'] as String,
        null,
      );
      return;
    }
    final local = await _readLocalAccounts();
    final account = local[username.toLowerCase()] as Map<String, dynamic>?;
    if (account != null &&
        (_lanDemo
            ? account['hash'] ==
                  _passwordHash(password, account['salt'] as String)
            : account['password'] == password)) {
      final user = AuthUser.fromJson(account['user'] as Map<String, dynamic>);
      await _startSession(user, 'local-${user.id}', null);
      return;
    }

    if (username.toLowerCase() == 'student@narxoz.kz') {
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (password != '123456') {
        throw const ApiException('Invalid email or password.');
      }
      const student = AuthUser(
        id: -1,
        username: 'student',
        email: 'student@narxoz.kz',
        firstName: 'Student',
        lastName: '',
        image: '',
        role: 'Customer',
      );
      await _startSession(student, 'local-lab-student', null);
      return;
    }

    if (_lanDemo) {
      throw const ApiException(
        'Проверьте имя пользователя и пароль локального аккаунта.',
      );
    }
    try {
      final data = await requestJson(
        'POST',
        apiUri('/auth/login'),
        body: {'username': username, 'password': password, 'expiresInMins': 60},
      ) as Map<String, dynamic>;
      await _startSession(
        AuthUser.fromJson(data),
        data['accessToken'] as String,
        data['refreshToken'] as String?,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 400) {
        throw const ApiException(
          'Invalid username or password.',
          statusCode: 400,
        );
      }
      rethrow;
    }
  }

  Future<void> register({
    required String fullName,
    required String username,
    required String email,
    required String password,
    required String role,
  }) async {
    if (lanSyncEnabled) {
      await lanRequest(
        'register',
        data: {
          'name': fullName,
          'username': username,
          'email': email,
          'password': password,
          'role': role,
        },
      );
      return;
    }
    final local = await _readLocalAccounts();
    final key = username.toLowerCase();
    if (local.containsKey(key)) {
      throw const ApiException('This username is already taken.');
    }

    final parts = fullName.trim().split(RegExp(r'\s+'));
    final firstName = parts.first;
    final lastName = parts.skip(1).join(' ');

    final data = _lanDemo
        ? null
        : await requestJson(
            'POST',
            apiUri('/users/add'),
            body: {
              'firstName': firstName,
              'lastName': lastName,
              'username': username,
              'email': email,
              'password': password,
            },
          ) as Map<String, dynamic>;

    final user = AuthUser(
      id:
          (data?['id'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      username: username,
      email: email,
      firstName: firstName,
      lastName: lastName,
      image: '',
      role: role,
    );
    if (_lanDemo) {
      final random = Random.secure();
      final salt = base64Encode(List.generate(24, (_) => random.nextInt(256)));
      local[key] = {
        'salt': salt,
        'hash': _passwordHash(password, salt),
        'user': user.toJson(),
      };
    } else {
      local[key] = {'password': password, 'user': user.toJson()};
    }
    await _write(_kLocalAccounts, jsonEncode(local));
  }

  Future<void> logout() async {
    if (lanSyncEnabled && _accessToken != null) {
      try {
        await lanRequest('logout', token: _accessToken, data: {});
      } catch (_) {
        // Local logout still succeeds if the server cannot be reached.
      }
    }
    await clearSession();
  }

  Future<void> clearSession() async {
    await _clearSession();
    notifyListeners();
  }

  // ---------- helpers ----------

  Future<void> _startSession(
    AuthUser user,
    String accessToken,
    String? refreshToken,
  ) async {
    _user = user;
    _accessToken = accessToken;
    _refreshToken = refreshToken;
    await _write(_kAccess, accessToken);
    if (refreshToken != null) {
      await _write(_kRefresh, refreshToken);
    } else {
      await _delete(_kRefresh);
    }
    await _write(_kUser, jsonEncode(user.toJson()));
    notifyListeners();
  }

  Future<void> _clearSession() async {
    _user = null;
    _accessToken = null;
    _refreshToken = null;
    try {
      await _delete(_kAccess);
      await _delete(_kRefresh);
      await _delete(_kUser);
    } catch (e) {
      debugPrint('Failed to clear session: $e');
    }
  }

  Future<Map<String, dynamic>> _readLocalAccounts() async {
    try {
      final raw = await _read(_kLocalAccounts);
      if (raw == null) return {};
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }
}
