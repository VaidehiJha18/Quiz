//vaidehi
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../models/student_quiz_models.dart';
import 'auth_service.dart';

typedef HeaderMap = Map<String, String>;

class QuizEngineService {
  final String? cookieHeader;
  final String? authToken;
  final AuthService _authService = AuthService();

  QuizEngineService({this.cookieHeader, this.authToken});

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
          detail = '$msg (${res.statusCode})';
        }
      }
    } catch (_) {}
    return detail;
  }

  Future<QuizSessionPayload> startQuizSession({
    required String token,
    String? studentId,
  }) async {
    final headers = await _headers();

    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/student/take-quiz/$token'),
      headers: headers,
    );

    if (res.statusCode != 200) {
      final message = _extractErrorMessage(res, 'Unable to start quiz');
      if (res.statusCode == 409 ||
          res.statusCode == 403 ||
          res.statusCode == 401) {
        throw Exception(message);
      }
      throw Exception(message);
    }

    final data = Map<String, dynamic>.from(jsonDecode(res.body));
    final quizMeta = Map<String, dynamic>.from(data['quiz'] ?? {});
    final rawQuestions = (data['questions'] ?? []) as List;

    final durationMinutes =
        int.tryParse((quizMeta['time_limit'] ?? 10).toString()) ?? 10;

    return QuizSessionPayload(
      token: token,
      title: (quizMeta['quiz_title'] ?? 'Quiz').toString(),
      durationSeconds: durationMinutes * 60,
      maxViolations: 3,
      questions: rawQuestions
          .map((q) => QuizQuestion.fromJson(Map<String, dynamic>.from(q)))
          .toList(),
    );
  }

  Future<JsonMap> submitQuizAttempt({
    required String token,
    String? studentId,
    required Map<String, String> answers,
    required bool autoSubmitted,
    required String submissionReason,
    required int durationSeconds,
    List<JsonMap> violations = const [],
  }) async {
    final deviceId = await _authService.getDeviceId();
    final headers = await _headers();

    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/student/submit-quiz'),
      headers: headers,
      body: jsonEncode({
        'token': token,
        if (studentId != null && studentId.isNotEmpty) 'student_id': studentId,
        'device_id': deviceId,
        'answers': answers,
        'auto_submitted': autoSubmitted,
        'submission_reason': submissionReason,
        'duration_seconds': durationSeconds,
      }),
    );

    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception(_extractErrorMessage(res, 'Quiz submission failed'));
    }

    return Map<String, dynamic>.from(jsonDecode(res.body));
  }
}