import 'dart:async';
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';

class LoginResult {
  final bool success;
  final String? message;
  final String? userId;
  final String? userName;
  final String? role;
  final String? cookieHeader;
  final Map<String, dynamic>? userJson;

  LoginResult({
    required this.success,
    this.message,
    this.userId,
    this.userName,
    this.role,
    this.cookieHeader,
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

  /// Sends email and password to Flask /auth/login on Render.
  Future<LoginResult> login(String email, String password) async {
    try {
      final response = await http
          .post(
            Uri.parse(ApiConfig.loginUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'email': email.trim(),
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 60));

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['user'] != null) {
        final rawUser = data['user'];
        final userMap = rawUser is Map<String, dynamic>
            ? rawUser
            : Map<String, dynamic>.from(rawUser as Map);
        final id = userMap['id'].toString();
        final name = userMap['name'].toString();
        final role = userMap['role'].toString();

        // Save user details securely on device
        await _storage.write(key: 'user_id', value: id);
        await _storage.write(key: 'user_name', value: name);
        await _storage.write(key: 'user_role', value: role);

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
  Future<dynamic> fetchProfile() async {
    try {
      final cookie = await getSessionCookie();
      final response = await http
          .get(
            Uri.parse(ApiConfig.profileUrl),
            headers: {
              'Content-Type': 'application/json',
              if (cookie != null) 'Cookie': cookie,
            },
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
    } catch (_) {}
    return null;
  }

  /// Reads saved session cookie for future authenticated API calls.
  Future<String?> getSessionCookie() async {
    return await _storage.read(key: 'session_cookie');
  }

  /// Clears saved session on logout.
  Future<void> logout() async {
    try {
      final cookie = await getSessionCookie();
      await http.post(
        Uri.parse(ApiConfig.logoutUrl),
        headers: {
          'Content-Type': 'application/json',
          if (cookie != null) 'Cookie': cookie,
        },
      );
    } catch (_) {
      // Clear local storage even if offline
    }
    await _storage.deleteAll();
  }
}