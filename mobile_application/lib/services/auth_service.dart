import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';

typedef AuthJsonMap = Map<String, dynamic>;
typedef HeaderMap = Map<String, String>;

class LoginResult {
  final bool success;
  final bool requiresConfirmation;
  final String? message;
  final String? userId;
  final String? userName;
  final String? role;
  final String? cookieHeader;
  final String? sessionToken;
  final String? deviceId;
  final AuthJsonMap? userJson;

  LoginResult({
    required this.success,
    this.requiresConfirmation = false,
    this.message,
    this.userId,
    this.userName,
    this.role,
    this.cookieHeader,
    this.sessionToken,
    this.deviceId,
    this.userJson,
  });
}

class SignupResult {
  final bool success;
  final String? message;

  SignupResult({
    required this.success,
    this.message,
  });
}

class AuthService {
  static const _storage = FlutterSecureStorage();
  static const String _deviceIdKey = 'auth_device_id';
  static const String _sessionTokenKey = 'auth_session_token';

  Future<String> getDeviceId() async {
    final existing = await _storage.read(key: _deviceIdKey);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final rng = Random.secure();
    final generated =
        'dev_${DateTime.now().millisecondsSinceEpoch}_${rng.nextInt(1 << 32).toRadixString(16)}_${rng.nextInt(1 << 32).toRadixString(16)}';
    await _storage.write(key: _deviceIdKey, value: generated);
    return generated;
  }

  Future<String?> getSessionToken() async {
    return await _storage.read(key: _sessionTokenKey);
  }

  Future<HeaderMap> buildSingleDeviceHeaders({
    String? cookieHeader,
    String? authToken,
  }) async {
    final deviceId = await getDeviceId();
    final cookie = cookieHeader ?? await getSessionCookie();
    final sessionToken = await getSessionToken();

    final headers = <String, String>{
      'Content-Type': 'application/json',
      'X-Device-Id': deviceId,
    };
    if (sessionToken != null && sessionToken.isNotEmpty) {
      headers['X-Session-Token'] = sessionToken;
    }
    if (cookie != null && cookie.isNotEmpty) {
      headers['Cookie'] = cookie;
    }
    if (authToken != null && authToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $authToken';
    }
    return headers;
  }

  /// Sends email, password, and device_id to Flask /auth/login on Render.
  /// If another session is active and [forceLogin] is false, returns
  /// [requiresConfirmation] = true so the UI can ask before kicking out the other device.
  Future<LoginResult> login(
    String email,
    String password, {
    bool forceLogin = false,
  }) async {
    try {
      final deviceId = await getDeviceId();
      final response = await http
          .post(
            Uri.parse(ApiConfig.loginUrl),
            headers: {
              'Content-Type': 'application/json',
              'X-Device-Id': deviceId,
            },
            body: jsonEncode({
              'email': email.trim(),
              'password': password,
              'device_id': deviceId,
              'force_login': forceLogin,
            }),
          )
          .timeout(const Duration(seconds: 60));

      final data = jsonDecode(response.body);

      if (response.statusCode == 409 &&
          data['code'] == 'ACTIVE_SESSION_EXISTS') {
        return LoginResult(
          success: false,
          requiresConfirmation: true,
          message: data['message']?.toString() ??
              'You are already logged in on another device. Logging in here will log you out from the other device.',
          deviceId: deviceId,
        );
      }

      if (response.statusCode == 200 && data['user'] != null) {
        final rawUser = data['user'];
        final userMap = rawUser is AuthJsonMap
            ? rawUser
            : AuthJsonMap.from(rawUser as Map);
        final id = userMap['id'].toString();
        final name = userMap['name'].toString();
        final role = userMap['role'].toString();
        final sessionToken = data['session_token']?.toString() ?? '';

        // Save user details and single-device session token securely
        await _storage.write(key: 'user_id', value: id);
        await _storage.write(key: 'user_name', value: name);
        await _storage.write(key: 'user_role', value: role);
        await _storage.write(key: _deviceIdKey, value: deviceId);
        if (sessionToken.isNotEmpty) {
          await _storage.write(key: _sessionTokenKey, value: sessionToken);
        }

        // Capture Flask session cookie so future API calls stay authenticated
        String? sessionCookie;
        final rawCookie = response.headers['set-cookie'];
        if (rawCookie != null && rawCookie.isNotEmpty) {
          sessionCookie = rawCookie.split(';').first;
          await _storage.write(key: 'session_cookie', value: sessionCookie);
        }

        return LoginResult(
          success: true,
          userId: id,
          userName: name,
          role: role,
          cookieHeader: sessionCookie,
          sessionToken: sessionToken,
          deviceId: deviceId,
          userJson: userMap,
        );
      } else {
        return LoginResult(
          success: false,
          message: data['message']?.toString() ?? 'Invalid email or password',
        );
      }
    } on TimeoutException {
      return LoginResult(
        success: false,
        message: 'Render server is waking up. Please tap Login again.',
      );
    } on FormatException {
      return LoginResult(
        success: false,
        message: 'Server is still starting up on Render. Wait 10s and retry.',
      );
    } catch (e) {
      return LoginResult(
        success: false,
        message: 'Network error. Check your internet connection.',
      );
    }
  }

  /// Sends name, email, and password to Flask /auth/signup on Render.
  Future<SignupResult> signup(
    String name,
    String email,
    String password,
  ) async {
    try {
      final response = await http
          .post(
            Uri.parse(ApiConfig.signupUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'name': name.trim(),
              'email': email.trim(),
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 60));

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 || response.statusCode == 201) {
        return SignupResult(
          success: true,
          message: data['message']?.toString() ??
              'Account created successfully! Please log in.',
        );
      } else {
        return SignupResult(
          success: false,
          message: data['message']?.toString() ?? 'Registration failed.',
        );
      }
    } on TimeoutException {
      return SignupResult(
        success: false,
        message: 'Render server is waking up. Please try again.',
      );
    } on FormatException {
      return SignupResult(
        success: false,
        message: 'Server is still starting up on Render. Wait 10s and retry.',
      );
    } catch (e) {
      return SignupResult(
        success: false,
        message: 'Network error. Check your internet connection.',
      );
    }
  }

  /// Fetches logged-in user profile details from Flask /auth/profile.
  Future<dynamic> fetchProfile({bool forceLogoutOn401 = true}) async {
    try {
      final headers = await buildSingleDeviceHeaders();
      final response = await http
          .get(
            Uri.parse(ApiConfig.profileUrl),
            headers: headers,
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      if (response.statusCode == 401 && forceLogoutOn401) {
        await clearLocalSession();
      }
    } catch (_) {}
    return null;
  }

  /// Reads saved session cookie for future authenticated API calls.
  Future<String?> getSessionCookie() async {
    return await _storage.read(key: 'session_cookie');
  }

  /// Clears stored session & auth keys while preserving the device ID.
  Future<void> clearLocalSession() async {
    final savedDeviceId = await _storage.read(key: _deviceIdKey);
    await _storage.deleteAll();
    if (savedDeviceId != null && savedDeviceId.isNotEmpty) {
      await _storage.write(key: _deviceIdKey, value: savedDeviceId);
    }
  }

  /// Clears saved session on logout.
  Future<void> logout() async {
    try {
      final headers = await buildSingleDeviceHeaders();
      await http.post(
        Uri.parse(ApiConfig.logoutUrl),
        headers: headers,
      );
    } catch (_) {
      // Clear local storage even if offline
    }
    await clearLocalSession();
  }
}