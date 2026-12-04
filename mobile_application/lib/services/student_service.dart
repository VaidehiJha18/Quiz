

//vaidehi
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../models/student_quiz_models.dart';

class StudentService {
  final String? cookieHeader;
  final String? authToken;

  StudentService({this.cookieHeader, this.authToken});

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (cookieHeader != null && cookieHeader!.isNotEmpty)
          'Cookie': cookieHeader!,
        if (authToken != null && authToken!.isNotEmpty)
          'Authorization': 'Bearer $authToken',
      };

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

  Future<List<AvailableQuizItem>> fetchAvailableQuizzes() async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/student/dashboard'),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw Exception('Failed to load available quizzes (${res.statusCode})');
    }
    final decoded = jsonDecode(res.body);
    final list = (decoded is List ? decoded : (decoded['quizzes'] ?? [])) as List;
    return list
        .map((e) => AvailableQuizItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<StudentHistoryItem>> fetchQuizHistory() async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/student/my-history'),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw Exception('Failed to load quiz history (${res.statusCode})');
    }
    final decoded = jsonDecode(res.body);
    final list = (decoded is List ? decoded : (decoded['history'] ?? [])) as List;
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
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/student/result/$attemptId'),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw Exception('Failed to load result review (${res.statusCode})');
    }
    return Map<String, dynamic>.from(jsonDecode(res.body));
  }
}