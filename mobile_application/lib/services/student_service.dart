
//vaidehi
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../models/student_quiz_models.dart';
import 'auth_service.dart';

typedef HeaderMap = Map<String, String>;

class StudentService {
  final String? cookieHeader;
  final String? authToken;
  final AuthService _authService = AuthService();

  StudentService({this.cookieHeader, this.authToken});

  Future<HeaderMap> _headers() async {
    return _authService.buildSingleDeviceHeaders(
      cookieHeader: cookieHeader,
      authToken: authToken,
    );
  }

  String _extractErrorMessage(http.Response res, String fallbackPrefix) {
    String detail = '$fallbackPrefix (${res.statusCode})';
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map && decoded['message'] != null) {
        final msg = decoded['message'].toString().trim();
        if (msg.isNotEmpty) {
          detail =
              res.statusCode == 401 ? '$msg (401)' : '$msg (${res.statusCode})';
        }
      }
    } catch (_) {}
    return detail;
  }

  static String extractQuizToken(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return '';
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.pathSegments.isNotEmpty) {
      return uri.pathSegments
          .lastWhere((s) => s.isNotEmpty, orElse: () => trimmed);
    }
    return trimmed;
  }

  Future<StudentProfile?> fetchStudentProfile() async {
    final headers = await _headers();
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/auth/profile'),
      headers: headers,
    );
    if (res.statusCode != 200) {
      return null;
    }
    final decoded = jsonDecode(res.body);
    if (decoded is! Map) return null;
    return StudentProfile.fromJson(Map<String, dynamic>.from(decoded));
  }

  Future<List<AvailableQuizItem>> fetchAvailableQuizzes() async {
    final headers = await _headers();
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/student/dashboard'),
      headers: headers,
    );
    if (res.statusCode != 200) {
      throw Exception(
        _extractErrorMessage(res, 'Failed to load available quizzes'),
      );
    }
    final decoded = jsonDecode(res.body);
    final list =
        (decoded is List ? decoded : (decoded['quizzes'] ?? [])) as List;
    return list
        .map((e) => AvailableQuizItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<StudentHistoryItem>> fetchQuizHistory() async {
    final headers = await _headers();
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/student/my-history'),
      headers: headers,
    );
    if (res.statusCode != 200) {
      throw Exception(
        _extractErrorMessage(res, 'Failed to load quiz history'),
      );
    }
    final decoded = jsonDecode(res.body);
    final list =
        (decoded is List ? decoded : (decoded['history'] ?? [])) as List;
    return list
        .map((e) => StudentHistoryItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  StudentKpis computeKpis({
    required List<AvailableQuizItem> available,
    required List<StudentHistoryItem> history,
  }) {
    final completed = history.where((h) => h.status == 'completed').length;
    final missed = history.where((h) => h.status == 'missed').length;
    final published = history.where((h) => h.isPublished).length;
    return StudentKpis(
      activeQuizzes: available.length,
      completed: completed,
      missed: missed,
      publishedResults: published,
    );
  }

  Future<JsonMap> fetchAttemptReview(String attemptId) async {
    final headers = await _headers();
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/student/result/$attemptId'),
      headers: headers,
    );
    if (res.statusCode != 200) {
      throw Exception(
        _extractErrorMessage(res, 'Failed to load result review'),
      );
    }
    return Map<String, dynamic>.from(jsonDecode(res.body));
  }
}