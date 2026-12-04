

//vaidehi
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../models/student_quiz_models.dart';

class QuizEngineService {
  final String? cookieHeader;
  final String? authToken;

  QuizEngineService({this.cookieHeader, this.authToken});

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (cookieHeader != null && cookieHeader!.isNotEmpty)
          'Cookie': cookieHeader!,
        if (authToken != null && authToken!.isNotEmpty)
          'Authorization': 'Bearer $authToken',
      };

  Future<QuizSessionPayload> startQuizSession({
    required String token,
    String? studentId,
  }) async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/student/take-quiz/$token'),
      headers: _headers,
    );

    if (res.statusCode != 200) {
      String message = 'Unable to start quiz (${res.statusCode})';
      try {
        final err = jsonDecode(res.body);
        if (err['message'] != null) message = err['message'].toString();
      } catch (_) {}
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
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/student/submit-quiz'),
      headers: _headers,
      body: jsonEncode({
        'token': token,
        if (studentId != null && studentId.isNotEmpty) 'student_id': studentId,
        'answers': answers,
        'auto_submitted': autoSubmitted,
        'submission_reason': submissionReason,
        'duration_seconds': durationSeconds,
      }),
    );

    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception('Quiz submission failed (${res.statusCode})');
    }

    return Map<String, dynamic>.from(jsonDecode(res.body));
  }
}